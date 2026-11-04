import builtins
import uuid
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.catalog.models import Product, SellingOption
from src.customers.service import CustomerService
from src.orders import committed, models, notifications, states
from src.orders.schemas import (
    OrderLineCustomer,
    OrderListResponse,
    OrderResponse,
    OrderSummary,
    Shortage,
)
from src.shared.errors import (
    DeliveryAddressRequiredException,
    EmptyOrderException,
    InvalidFixedQuantityException,
    OrderNotFoundException,
    ProductInactiveException,
    SellingOptionInactiveException,
    StoreNotFoundException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.money import price_for_base_quantity
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext


class OrderService:
    @staticmethod
    async def place(db: AsyncSession, *, store_id: uuid.UUID, request: Any) -> models.Order:
        if not request.lines:
            raise EmptyOrderException()
        if request.fulfilment == "delivery" and not (
            request.delivery_address and request.delivery_address.strip()
        ):
            raise DeliveryAddressRequiredException()

        # lock store row
        from src.stores.models import Store

        store = await db.get(Store, store_id, with_for_update=True)
        if store is None:
            raise StoreNotFoundException()

        # next number
        max_num = await db.scalar(
            select(func.max(models.Order.number)).where(models.Order.store_id == store_id)
        )
        number = (max_num or 0) + 1

        # load products/options
        product_ids = [line.product_id for line in request.lines]
        option_ids = [line.selling_option_id for line in request.lines]
        products = {
            p.id: p
            for p in (
                await db.execute(
                    select(Product).where(Product.store_id == store_id, Product.id.in_(product_ids))
                )
            )
            .scalars()
            .all()
        }
        options = {
            o.id: o
            for o in (
                await db.execute(
                    select(SellingOption).where(
                        SellingOption.store_id == store_id, SellingOption.id.in_(option_ids)
                    )
                )
            )
            .scalars()
            .all()
        }

        # validate
        lines_data = []
        for idx, line in enumerate(request.lines):
            prod = products.get(line.product_id)
            if prod is None or not prod.is_active:
                raise ProductInactiveException()
            opt = options.get(line.selling_option_id)
            if opt is None or not opt.is_active or opt.product_id != prod.id:
                raise SellingOptionInactiveException()
            if opt.kind == "fixed":
                if line.base_quantity % opt.base_units_per_input_unit != 0:
                    raise InvalidFixedQuantityException()
            line_total = price_for_base_quantity(
                base_quantity=line.base_quantity,
                price_paise=opt.price_paise,
                priced_base_quantity=opt.priced_base_quantity,
            )
            lines_data.append((idx, line, prod, opt, line_total))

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
            delivery_address=(
                request.delivery_address.strip()
                if (request.fulfilment == "delivery" and request.delivery_address)
                else None
            ),
            payment_method="cod",
            placed_total_paise=sum(ld[4] for ld in lines_data),
            version=1,
        )
        db.add(order)
        await db.flush()

        for idx, line, prod, opt, line_total in lines_data:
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
                base_quantity=line.base_quantity,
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
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        bill_total = None
        if order.bill_id is not None:
            from src.billing.models import Bill

            bt = await db.scalar(select(Bill.total_paise).where(Bill.id == order.bill_id))
            bill_total = bt
        return to_order_response(order, avail, bill_total)

    @staticmethod
    async def list(
        db: AsyncSession,
        tenant: TenantContext,
        statuses: list[str] | None,
        limit: int,
        cursor: str | None,
    ) -> OrderListResponse:
        import base64
        from datetime import datetime

        VALID_STATUSES = {
            "placed",
            "accepted",
            "packed",
            "out_for_delivery",
            "ready_for_pickup",
            "completed",
            "declined",
            "cancelled",
            "returned",
        }
        if statuses:
            for s in statuses:
                if s not in VALID_STATUSES:
                    raise ValidationException(code="invalid_status")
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
                raw = base64.b64decode(cursor, validate=True).decode()
                parts = raw.split("|", 1)
                if len(parts) != 2:
                    raise ValueError("bad cursor")
                c_created = parts[0]
                c_id = parts[1]
                c_dt = datetime.fromisoformat(c_created)
                stmt = stmt.where(
                    (models.Order.created_at > c_dt)
                    | ((models.Order.created_at == c_dt) & (models.Order.id > uuid.UUID(c_id)))
                )
            except Exception:
                raise ValidationException(code="invalid_cursor") from None
        stmt = stmt.limit(limit + 1)
        rows = (await db.execute(stmt)).scalars().all()
        has_more = len(rows) > limit
        rows = rows[:limit]
        bill_ids = [o.bill_id for o in rows if o.bill_id is not None]
        bill_totals = {}
        if bill_ids:
            from src.billing.models import Bill

            bt_rows = (
                await db.execute(select(Bill.id, Bill.total_paise).where(Bill.id.in_(bill_ids)))
            ).all()
            bill_totals = {r[0]: r[1] for r in bt_rows}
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
                    customer=OrderLineCustomer(
                        id=o.customer.id,
                        phone_number=o.customer.phone_number,
                        display_name=o.customer.display_name,
                    ),
                    placed_total_paise=o.placed_total_paise,
                    bill_id=o.bill_id,
                    bill_total_paise=bill_totals.get(o.bill_id) if o.bill_id is not None else None,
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
    async def open_orders_for(
        db: AsyncSession, *, store_id: uuid.UUID, customer_phone: str
    ) -> builtins.list[models.Order]:
        from src.customers.models import Customer
        from src.shared.security import normalize_phone_number

        phone = normalize_phone_number(customer_phone)
        cust = await db.scalar(
            select(Customer).where(Customer.store_id == store_id, Customer.phone_number == phone)
        )
        if cust is None:
            return []
        stmt = select(models.Order).where(
            models.Order.store_id == store_id,
            models.Order.customer_id == cust.id,
            models.Order.status.in_(
                ["placed", "accepted", "packed", "out_for_delivery", "ready_for_pickup"]
            ),
        )
        return list((await db.execute(stmt)).scalars().all())

    @staticmethod
    async def recent_completed_for(
        db: AsyncSession, *, store_id: uuid.UUID, customer_phone: str, limit: int = 5
    ) -> builtins.list[models.Order]:
        from src.customers.models import Customer
        from src.shared.security import normalize_phone_number

        phone = normalize_phone_number(customer_phone)
        cust = await db.scalar(
            select(Customer).where(Customer.store_id == store_id, Customer.phone_number == phone)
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

    @staticmethod
    async def accept(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> "OrderResponse":
        import json

        from src.sync.revisions import flush_sync_changes, mark_sync_changed

        route = "/api/v1/orders/{order_id}/accept"
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body=None,
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            # replay stored response
            data = json.loads(claim.response_body or "{}")
            resp = OrderResponse.model_validate(data)
            return resp

        # lock order
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status
        new_status = states.next_status(order.status, order.fulfilment, "accept")
        # compute shortages
        product_ids = [line.product_id for line in order.lines]
        # lock products ascending
        from src.catalog.models import Product

        prods = (
            (
                await db.execute(
                    select(Product)
                    .where(Product.store_id == tenant.store_id, Product.id.in_(product_ids))
                    .order_by(Product.id)
                    .with_for_update()
                )
            )
            .scalars()
            .all()
        )
        prod_map = {p.id: p for p in prods}
        committed_map = await committed.committed_by_product(
            db, store_id=tenant.store_id, product_ids=product_ids, exclude_order_id=order.id
        )
        shortages: list[dict[str, object]] = []
        req_by_product: dict[uuid.UUID, int] = {}
        for line in order.lines:
            req_by_product[line.product_id] = (
                req_by_product.get(line.product_id, 0) + line.base_quantity
            )
        for pid, req in req_by_product.items():
            p = prod_map.get(pid)
            avail_stock = p.stock_base_quantity if p else 0
            committed_other = committed_map.get(pid, 0)
            available = avail_stock - committed_other
            if available < req:
                shortages.append(
                    {
                        "product_id": pid,
                        "product_name": next(
                            line.product_name for line in order.lines if line.product_id == pid
                        ),
                        "required": req,
                        "available": available,
                    }
                )
        # mutate
        order.status = new_status
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="accept",
            actor_user_id=tenant.user_id,
            remark=None,
        )
        db.add(event)
        order.version += 1
        await db.flush()
        await notifications.order_status_changed(db, order=order, event=event)
        # mark sync
        mark_sync_changed(db, tenant.store_id, "stock")
        # load relations
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        resp = to_order_response(order, avail)
        # set shortages on response
        resp.shortages = [
            Shortage(
                product_id=uuid.UUID(str(s["product_id"])),
                product_name=str(s["product_name"]),
                required=int(str(s["required"])),
                available=int(str(s["available"])),
            )
            for s in shortages
        ]
        # idempotency complete
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def decline(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        remark: str,
    ) -> "OrderResponse":
        import json

        from src.sync.revisions import flush_sync_changes

        route = "/api/v1/orders/{order_id}/decline"
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body={"remark": remark},
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            data = json.loads(claim.response_body or "{}")
            return OrderResponse.model_validate(data)

        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status
        new_status = states.next_status(order.status, order.fulfilment, "decline")
        order.status = new_status
        order.status_reason = remark
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="decline",
            actor_user_id=tenant.user_id,
            remark=remark,
        )
        db.add(event)
        order.version += 1
        await db.flush()
        await notifications.order_status_changed(db, order=order, event=event)
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        import sys

        print("DEBUG decline order.version=", order.version, "resp.version before", file=sys.stderr)
        resp = to_order_response(order, avail)
        print("DEBUG resp.version=", resp.version, file=sys.stderr)
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def cancel(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        remark: str,
    ) -> "OrderResponse":
        import json

        from src.sync.revisions import flush_sync_changes, mark_sync_changed

        route = "/api/v1/orders/{order_id}/cancel"
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body={"remark": remark},
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            data = json.loads(claim.response_body or "{}")
            return OrderResponse.model_validate(data)

        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status
        new_status = states.next_status(order.status, order.fulfilment, "cancel")
        order.status = new_status
        order.status_reason = remark
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="cancel",
            actor_user_id=tenant.user_id,
            remark=remark,
        )
        db.add(event)
        order.version += 1
        await db.flush()
        if prev_status == "accepted":
            mark_sync_changed(db, tenant.store_id, "stock")
        await notifications.order_status_changed(db, order=order, event=event)
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        resp = to_order_response(order, avail)
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def pack(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request: Any,
    ) -> "OrderResponse":
        import json

        from src.billing.models import Bill, BillLine
        from src.billing.numbers import next_bill_number
        from src.billing.stock_step import deduct_stock_for_bill
        from src.catalog.models import Product
        from src.shared.errors import (
            InsufficientStockException,
            InvalidPackedQuantityException,
            InvalidPackLinesException,
            NothingPackedException,
        )
        from src.sync.revisions import flush_sync_changes, mark_sync_changed

        route = "/api/v1/orders/{order_id}/pack"
        body = {"lines": [line.model_dump(mode="json") for line in request.lines]}
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body=body,
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            data = json.loads(claim.response_body or "{}")
            return OrderResponse.model_validate(data)

        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .options(selectinload(models.Order.lines))
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status
        new_status = states.next_status(order.status, order.fulfilment, "pack")

        # validate line ids exactly
        order_line_ids = [line.id for line in order.lines]
        order_line_set = set(order_line_ids)
        req_ids = [line.order_line_id for line in request.lines]
        if len(req_ids) != len(set(req_ids)) or set(req_ids) != order_line_set:
            raise InvalidPackLinesException()

        line_map = {line.id: line for line in order.lines}

        # per-line validation
        for pl in request.lines:
            ol = line_map[pl.order_line_id]
            packed = pl.packed_base_quantity
            if packed > 0 and pl.confirmed_by is None:
                raise InvalidPackedQuantityException(
                    details={"order_line_id": str(ol.id), "reason": "confirmed_by_required"}
                )
            if ol.selling_option_kind == "fixed":
                if packed % ol.base_units_per_input_unit != 0:
                    raise InvalidPackedQuantityException(
                        details={"order_line_id": str(ol.id), "reason": "not_whole_packs"}
                    )
                if packed > ol.base_quantity:
                    raise InvalidPackedQuantityException(
                        details={"order_line_id": str(ol.id), "reason": "over_ordered"}
                    )
            else:
                extra = packed - ol.base_quantity
                if extra > 0:
                    # defer stock check; collect
                    pass

        # measured extra stock check
        # lock products ascending
        measured_extras: dict[uuid.UUID, int] = {}
        for pl in request.lines:
            ol = line_map[pl.order_line_id]
            packed = pl.packed_base_quantity
            if ol.selling_option_kind != "fixed":
                extra = packed - ol.base_quantity
                if extra > 0:
                    measured_extras[ol.product_id] = measured_extras.get(ol.product_id, 0) + extra

        # all zero?
        if all(pl.packed_base_quantity == 0 for pl in request.lines):
            raise NothingPackedException()

        # allocate bill number under store lock (order -> store -> products)
        bill_number = await next_bill_number(db, tenant.store_id)

        # lock every product on the order once, ascending
        all_pids = sorted({line.product_id for line in order.lines})
        if all_pids:
            await db.execute(
                select(Product)
                .where(Product.store_id == tenant.store_id, Product.id.in_(all_pids))
                .order_by(Product.id)
                .with_for_update()
            )

        # measured loose-extras check
        if measured_extras:
            committed_map = await committed.committed_by_product(
                db, store_id=tenant.store_id, product_ids=list(measured_extras.keys())
            )
            prod_rows = await db.execute(
                select(Product).where(
                    Product.store_id == tenant.store_id,
                    Product.id.in_(list(measured_extras.keys())),
                )
            )
            prod_map = {p.id: p for p in prod_rows.scalars().all()}
            for pid, extra in measured_extras.items():
                p = prod_map.get(pid)
                stock = p.stock_base_quantity if p else 0
                committed_other = committed_map.get(pid, 0)
                available = stock - committed_other
                if extra > available:
                    for pl in request.lines:
                        ol = line_map[pl.order_line_id]
                        if (
                            ol.product_id == pid
                            and (pl.packed_base_quantity - ol.base_quantity) > 0
                        ):
                            raise InvalidPackedQuantityException(
                                details={"order_line_id": str(ol.id), "reason": "over_available"}
                            )
                            break

        # create bill
        bill_total = 0
        bill = Bill(
            store_id=tenant.store_id,
            number=bill_number,
            status="awaiting_payment",
            creator_user_id=tenant.user_id,
            version=1,
            total_paise=0,
        )
        db.add(bill)
        await db.flush()

        for pl in request.lines:
            ol = line_map[pl.order_line_id]
            packed = pl.packed_base_quantity
            ol.packed_base_quantity = packed
            ol.confirmed_by = pl.confirmed_by if packed > 0 else None
            if packed <= 0:
                continue
            line_total = price_for_base_quantity(
                base_quantity=packed,
                price_paise=ol.unit_price_paise,
                priced_base_quantity=ol.priced_base_quantity,
            )
            bill_total += line_total
            bl = BillLine(
                store_id=tenant.store_id,
                bill_id=bill.id,
                product_id=ol.product_id,
                selling_option_id=ol.selling_option_id,
                product_name=ol.product_name,
                selling_option_label=ol.selling_option_label,
                selling_option_kind=ol.selling_option_kind,
                product_base_unit=ol.product_base_unit,
                base_units_per_input_unit=ol.base_units_per_input_unit,
                base_quantity=packed,
                unit_price_paise=ol.unit_price_paise,
                priced_base_quantity=ol.priced_base_quantity,
                line_total_paise=line_total,
            )
            db.add(bl)

        bill.total_paise = bill_total
        await db.flush()

        # deduct stock
        try:
            await deduct_stock_for_bill(
                db, store_id=tenant.store_id, actor_user_id=tenant.user_id, bill=bill
            )
        except InsufficientStockException:
            raise

        # stock changed as a result of packing; bump sync revision explicitly
        # (do not rely on deduct_stock_for_bill to signal this)
        mark_sync_changed(db, tenant.store_id, "stock")

        order.status = new_status
        order.bill_id = bill.id
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="pack",
            actor_user_id=tenant.user_id,
            remark=None,
        )
        order.version += 1
        db.add(event)
        await db.flush()
        await notifications.order_status_changed(db, order=order, event=event)
        # committed released (accepted->packed): mark stock sync
        mark_sync_changed(db, tenant.store_id, "stock")
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        resp = to_order_response(order, avail)
        resp.bill_total_paise = bill_total
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def hand_over(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> "OrderResponse":
        import json

        from src.sync.revisions import flush_sync_changes

        route = "/api/v1/orders/{order_id}/hand-over"
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body=None,
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            data = json.loads(claim.response_body or "{}")
            return OrderResponse.model_validate(data)

        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status
        new_status = states.next_status(order.status, order.fulfilment, "hand_over")
        order.status = new_status
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="hand_over",
            actor_user_id=tenant.user_id,
            remark=None,
        )
        order.version += 1
        db.add(event)
        await db.flush()
        await notifications.order_status_changed(db, order=order, event=event)
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        resp = to_order_response(order, avail)
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def pay(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request: Any,
    ) -> "OrderResponse":
        import json

        from src.billing.models import Bill
        from src.billing.payment_step import record_settlement, validate_settlement
        from src.billing.schemas import CashCheckoutRequest, UpiCheckoutRequest
        from src.sync.revisions import flush_sync_changes

        route = "/api/v1/orders/{order_id}/pay"
        body = request.model_dump(mode="json")
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body=body,
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            data = json.loads(claim.response_body or "{}")
            return OrderResponse.model_validate(data)

        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .options(selectinload(models.Order.lines), selectinload(models.Order.customer))
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status

        new_status = states.next_status(order.status, order.fulfilment, "pay")

        if order.bill_id is None:
            raise OrderNotFoundException()
        bill = await db.scalar(
            select(Bill)
            .where(Bill.id == order.bill_id, Bill.store_id == tenant.store_id)
            .options(selectinload(Bill.lines), selectinload(Bill.settlement))
            .with_for_update()
        )
        if bill is None:
            raise OrderNotFoundException()

        if request.method == "cash":
            checkout_req = CashCheckoutRequest(
                method="cash", amount_tendered_paise=request.amount_tendered_paise, customer=None
            )
        else:
            checkout_req = UpiCheckoutRequest(
                method="upi",
                upi_confirmation="manual",
                upi_reference=request.upi_reference,
                customer=None,
            )  # type: ignore[assignment]

        await validate_settlement(
            db,
            store_id=tenant.store_id,
            request=checkout_req,
            total_paise=bill.total_paise,
            customer=order.customer,
        )

        await record_settlement(
            db,
            store_id=tenant.store_id,
            actor_user_id=tenant.user_id,
            bill=bill,
            request=checkout_req,
            customer=order.customer,
            total_paise=bill.total_paise,
        )

        order.status = new_status
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="pay",
            actor_user_id=tenant.user_id,
            remark=None,
        )
        db.add(event)
        await db.flush()
        order.version += 1
        await notifications.order_status_changed(db, order=order, event=event)
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        resp = to_order_response(order, avail)
        resp.bill_total_paise = bill.total_paise
        # attach settlement info not needed; bill loaded separately by tests via API
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def return_order(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        remark: str,
    ) -> "OrderResponse":
        import json

        from src.billing.models import Bill
        from src.catalog.models import Product
        from src.inventory.models import InventoryLedgerEntry
        from src.sync.revisions import flush_sync_changes, mark_sync_changed

        route = "/api/v1/orders/{order_id}/return"
        req_hash = canonical_request_hash(
            path_params={"order_id": order_id},
            body={"remark": remark},
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=route,
            idempotency_key=idempotency_key,
            request_hash=req_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            data = json.loads(claim.response_body or "{}")
            return OrderResponse.model_validate(data)

        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order_id, models.Order.store_id == tenant.store_id)
            .options(selectinload(models.Order.lines))
            .with_for_update()
        )
        if order is None:
            raise OrderNotFoundException()
        if order.version != expected_version:
            raise VersionConflictException(details={"current_version": order.version})
        prev_status = order.status
        new_status = states.next_status(order.status, order.fulfilment, "return")

        bill: Bill | None = None
        if order.bill_id is not None:
            bill = await db.scalar(
                select(Bill)
                .where(Bill.id == order.bill_id, Bill.store_id == tenant.store_id)
                .options(selectinload(Bill.lines))
                .with_for_update()
            )

        # lock products ascending
        product_ids = []
        if bill is not None:
            product_ids = sorted({bl.product_id for bl in bill.lines})
        if product_ids:
            prods = (
                (
                    await db.execute(
                        select(Product)
                        .where(Product.store_id == tenant.store_id, Product.id.in_(product_ids))
                        .order_by(Product.id)
                        .with_for_update()
                    )
                )
                .scalars()
                .all()
            )
            prod_map = {p.id: p for p in prods}
            assert bill is not None
            # aggregate per product from bill lines
            qty_by_product: dict[uuid.UUID, int] = {}
            for bl in bill.lines:
                qty_by_product[bl.product_id] = (
                    qty_by_product.get(bl.product_id, 0) + bl.base_quantity
                )
            for pid, qty in qty_by_product.items():
                p = prod_map.get(pid)
                if p is not None:
                    p.stock_base_quantity += qty
                    p.version += 1
                    entry = InventoryLedgerEntry(
                        store_id=tenant.store_id,
                        product_id=pid,
                        type="return",
                        delta_base_quantity=qty,
                        bill_id=bill.id,
                        actor_user_id=tenant.user_id,
                        reason=f"Returned order #{order.number}",
                    )
                    db.add(entry)
            if bill is not None:
                bill.status = "cancelled"
                bill.version += 1
                mark_sync_changed(db, tenant.store_id, "stock")

        order.status = new_status
        order.status_reason = remark
        event = models.OrderEvent(
            store_id=tenant.store_id,
            order_id=order.id,
            from_status=prev_status,
            to_status=new_status,
            action="return",
            actor_user_id=tenant.user_id,
            remark=remark,
        )
        order.version += 1
        db.add(event)
        await db.flush()
        await notifications.order_status_changed(db, order=order, event=event)
        _v = order.version
        order = await db.scalar(
            select(models.Order)
            .where(models.Order.id == order.id)
            .options(
                selectinload(models.Order.lines),
                selectinload(models.Order.events),
                selectinload(models.Order.customer),
            )
            .execution_options(populate_existing=True)
        )
        assert order is not None
        assert order is not None
        order.version = _v
        avail = await committed.available_by_product(
            db, store_id=tenant.store_id, product_ids=[line.product_id for line in order.lines]
        )
        resp = to_order_response(order, avail)
        await ScopedIdempotency.complete(
            db, claim=claim, response_code=200, response_body=resp.model_dump_json()
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp


def to_order_response(
    order: models.Order, available: dict[uuid.UUID, int], bill_total_paise: int | None = None
) -> OrderResponse:
    from src.orders.schemas import OrderEventResponse, OrderLineCustomer, OrderLineResponse

    customer = order.customer
    lines = []
    for line in sorted(order.lines, key=lambda x: x.position):
        lines.append(
            OrderLineResponse(
                id=line.id,
                product_id=line.product_id,
                product_name=line.product_name,
                selling_option_id=line.selling_option_id,
                selling_option_label=line.selling_option_label,
                selling_option_kind=line.selling_option_kind,
                product_base_unit=line.product_base_unit,
                base_units_per_input_unit=line.base_units_per_input_unit,
                base_quantity=line.base_quantity,
                unit_price_paise=line.unit_price_paise,
                priced_base_quantity=line.priced_base_quantity,
                line_total_paise=line.line_total_paise,
                packed_base_quantity=line.packed_base_quantity,
                confirmed_by=line.confirmed_by,
                available_base_quantity=available.get(line.product_id, 0),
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
        bill_total_paise=bill_total_paise,
        status_reason=order.status_reason,
        version=order.version,
        created_at=order.created_at,
        updated_at=order.updated_at,
        lines=lines,
        events=events,
    )


async def _available_for_order(
    db: AsyncSession, store_id: uuid.UUID, order: models.Order
) -> dict[uuid.UUID, int]:
    from src.catalog.models import Product

    product_ids = [line.product_id for line in order.lines]
    committed_map = await committed.committed_by_product(
        db, store_id=store_id, product_ids=product_ids
    )
    prods = await db.execute(
        select(Product.id, Product.stock_base_quantity).where(
            Product.store_id == store_id, Product.id.in_(product_ids)
        )
    )
    stock = dict(prods.all())
    out = {}
    for pid in product_ids:
        out[pid] = stock.get(pid, 0) - committed_map.get(pid, 0)
    return out
