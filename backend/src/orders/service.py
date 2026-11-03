import uuid
from typing import Optional

from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.catalog.models import Product, SellingOption
from src.customers.service import CustomerService
from src.orders import committed, models, notifications, states
from src.orders.schemas import OrderResponse, OrderSummary, OrderListResponse
from src.shared.errors import (
    DeliveryAddressRequiredException,
    EmptyOrderException,
    InvalidFixedQuantityException,
    OrderNotFoundException,
    ProductInactiveException,
    SellingOptionInactiveException,
)
from src.shared.money import price_for_base_quantity
from src.stores.dependencies import TenantContext
from src.shared.models import utc_now


class OrderService:
    @staticmethod
    async def place(db: AsyncSession, *, store_id: uuid.UUID, request) -> models.Order:
        if not request.lines:
            raise EmptyOrderException()
        if request.fulfilment == "delivery" and not (request.delivery_address and request.delivery_address.strip()):
            raise DeliveryAddressRequiredException()

        # lock store row
        from src.stores.models import Store

        store = await db.get(Store, store_id, with_for_update=True)
        if store is None:
            raise OrderNotFoundException()

        # next number
        max_num = await db.scalar(
            select(func.max(models.Order.number)).where(models.Order.store_id == store_id)
        )
        number = (max_num or 0) + 1

        # load products/options
        product_ids = [l.product_id for l in request.lines]
        option_ids = [l.selling_option_id for l in request.lines]
        products = {
            p.id: p
            for p in (
                await db.execute(
                    select(Product).where(Product.store_id == store_id, Product.id.in_(product_ids))
                )
            ).scalars().all()
        }
        options = {
            o.id: o
            for o in (
                await db.execute(
                    select(SellingOption).where(
                        SellingOption.store_id == store_id, SellingOption.id.in_(option_ids)
                    )
                )
            ).scalars().all()
        }

        # validate
        lines_data = []
        for idx, l in enumerate(request.lines):
            prod = products.get(l.product_id)
            if prod is None or not prod.is_active:
                raise ProductInactiveException()
            opt = options.get(l.selling_option_id)
            if opt is None or not opt.is_active or opt.product_id != prod.id:
                raise SellingOptionInactiveException()
            if opt.kind == "fixed":
                if l.base_quantity % opt.base_units_per_input_unit != 0:
                    raise InvalidFixedQuantityException()
            line_total = price_for_base_quantity(
                opt.price_paise, opt.priced_base_quantity, l.base_quantity
            )
            lines_data.append((idx, l, prod, opt, line_total))

        customer = await CustomerService.upsert_for_checkout(
            db,
            store_id=store_id,
            phone_number=request.customer_phone,
            display_name=request.customer_name.strip() or request.customer_phone,
        )

        order = models.Order(
            store_id=store_id,
            number=number,
            customer_id=customer.id,
            conversation_id=request.conversation_id,
            status="placed",
            fulfilment=request.fulfilment,
            delivery_address=request.delivery_address.strip() if request.delivery_address else None,
            payment_method="cod",
            placed_total_paise=sum(ld[4] for ld in lines_data),
            version=1,
        )
        db.add(order)
        await db.flush()

        for idx, l, prod, opt, line_total in lines_data:
            ol = models.OrderLine(
                store_id=store_id,
                order_id=order.id,
                product_id=prod.id,
                selling_option_id=opt.id,
                product_name=prod.name,
                selling_option_label=opt.label,
                selling_option_kind=opt.kind,
                product_base_unit=prod.base_unit,
                base_units_per_input_unit=opt.base_units_per_input_unit,
                base_quantity=l.base_quantity,
                unit_price_paise=opt.price_paise,
                priced_base_quantity=opt.priced_base_quantity,
                line_total_paise=line_total,
                position=idx,
            )
            db.add(ol)

        event = models.OrderEvent(
            store_id=store_id,
            order_id=order.id,
            from_status=None,
            to_status="placed",
            action="place",
            actor_user_id=None,
            remark=None,
        )
        db.add(event)
        await db.flush()

        order.customer = customer
        await notifications.order_status_changed(db, order=order, event=event)
        return order

    @staticmethod
    async def get(db: AsyncSession, tenant: TenantContext, order_id: uuid.UUID) -> OrderResponse:
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
        )
        if order is None:
            raise OrderNotFoundException()
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[l.product_id for l in order.lines]
        )
        return to_order_response(order, avail)

    @staticmethod
    async def list(db, tenant, statuses, limit, cursor) -> OrderListResponse:
        import base64
        import json

        if limit < 1:
            limit = 1
        if limit > 100:
            limit = 100

        stmt = (
            select(models.Order)
            .where(models.Order.store_id == tenant.store_id)
            .options(selectinload(models.Order.lines), selectinload(models.Order.customer))
            .order_by(models.Order.created_at.asc(), models.Order.id.asc())
        )
        if statuses:
            stmt = stmt.where(models.Order.status.in_(statuses))
        if cursor:
            try:
                raw = base64.b64decode(cursor).decode()
                parts = raw.split("|", 1)
                c_created = parts[0]
                c_id = parts[1]
                from datetime import datetime

                c_dt = datetime.fromisoformat(c_created)
                stmt = stmt.where(
                    (models.Order.created_at > c_dt)
                    | ((models.Order.created_at == c_dt) & (models.Order.id > uuid.UUID(c_id)))
                )
            except Exception:
                pass
        stmt = stmt.limit(limit + 1)
        rows = (await db.execute(stmt)).scalars().all()
        has_more = len(rows) > limit
        rows = rows[:limit]
        items = []
        for o in rows:
            items.append(
                OrderSummary(
                    id=o.id,
                    number=o.number,
                    status=o.status,
                    fulfilment=o.fulfilment,
                    delivery_address=o.delivery_address,
                    payment_method=o.payment_method,
                    customer=o.customer,
                    placed_total_paise=o.placed_total_paise,
                    bill_id=o.bill_id,
                    bill_total_paise=None,
                    status_reason=o.status_reason,
                    version=o.version,
                    created_at=o.created_at,
                    updated_at=o.updated_at,
                    line_count=len(o.lines),
                )
            )
        next_cursor = None
        if has_more and rows:
            last = rows[-1]
            next_cursor = base64.b64encode(
                f"{last.created_at.isoformat()}|{last.id}".encode()
            ).decode()
        return OrderListResponse(items=items, next_cursor=next_cursor)

    @staticmethod
    async def open_orders_for(db, *, store_id, customer_phone) -> list:
        from src.customers.models import Customer

        cust = await db.scalar(
            select(Customer).where(Customer.store_id == store_id, Customer.phone_number == customer_phone)
        )
        if cust is None:
            return []
        stmt = select(models.Order).where(
            models.Order.store_id == store_id,
            models.Order.customer_id == cust.id,
            models.Order.status.in_(["placed", "accepted", "packed", "out_for_delivery", "ready_for_pickup"]),
        )
        return list((await db.execute(stmt)).scalars().all())

    @staticmethod
    async def recent_completed_for(db, *, store_id, customer_phone, limit=5) -> list:
        from src.customers.models import Customer

        cust = await db.scalar(
            select(Customer).where(Customer.store_id == store_id, Customer.phone_number == customer_phone)
        )
        if cust is None:
            return []
        stmt = (
            select(models.Order)
            .where(
                models.Order.store_id == store_id,
                models.Order.customer_id == cust.id,
                models.Order.status == "completed",
            )
            .order_by(models.Order.created_at.desc())
            .limit(limit)
        )
        return list((await db.execute(stmt)).scalars().all())


def to_order_response(order, available) -> OrderResponse:
    from src.orders.schemas import OrderLineResponse, OrderEventResponse, OrderLineCustomer

    customer = order.customer
    lines = []
    for l in sorted(order.lines, key=lambda x: x.position):
        lines.append(
            OrderLineResponse(
                id=l.id,
                product_id=l.product_id,
                product_name=l.product_name,
                selling_option_id=l.selling_option_id,
                selling_option_label=l.selling_option_label,
                selling_option_kind=l.selling_option_kind,
                product_base_unit=l.product_base_unit,
                base_units_per_input_unit=l.base_units_per_input_unit,
                base_quantity=l.base_quantity,
                unit_price_paise=l.unit_price_paise,
                priced_base_quantity=l.priced_base_quantity,
                line_total_paise=l.line_total_paise,
                packed_base_quantity=l.packed_base_quantity,
                confirmed_by=l.confirmed_by,
                available_base_quantity=available.get(l.product_id, 0),
            )
        )
    events = [
        OrderEventResponse(
            from_status=e.from_status,
            to_status=e.to_status,
            action=e.action,
            actor_user_id=e.actor_user_id,
            remark=e.remark,
            created_at=e.created_at,
        )
        for e in sorted(order.events, key=lambda x: x.created_at)
    ]
    return OrderResponse(
        id=order.id,
        number=order.number,
        status=order.status,
        fulfilment=order.fulfilment,
        delivery_address=order.delivery_address,
        payment_method=order.payment_method,
        customer=OrderLineCustomer(
            id=customer.id, phone_number=customer.phone_number, display_name=customer.display_name
        ),
        placed_total_paise=order.placed_total_paise,
        bill_id=order.bill_id,
        bill_total_paise=None,
        status_reason=order.status_reason,
        version=order.version,
        created_at=order.created_at,
        updated_at=order.updated_at,
        lines=lines,
        events=events,
    )


async def _available_for_order(db, store_id, order):
    from src.catalog.models import Product

    product_ids = [l.product_id for l in order.lines]
    committed_map = await committed.committed_by_product(db, store_id=store_id, product_ids=product_ids)
    prods = await db.execute(
        select(Product.id, Product.stock_base_quantity).where(Product.store_id == store_id, Product.id.in_(product_ids))
    )
    stock = {pid: s for pid, s in prods.all()}
    out = {}
    for pid in product_ids:
        out[pid] = stock.get(pid, 0) - committed_map.get(pid, 0)
    return out