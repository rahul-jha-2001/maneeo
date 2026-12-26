import base64
import builtins
import uuid
from collections import defaultdict
from datetime import datetime

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillLine, BillSettlement
from src.billing.numbers import next_bill_number
from src.billing.payment_step import record_settlement, validate_settlement
from src.billing.schemas import (
    CashCheckoutRequest,
    CheckoutRequest,
    CreditCheckoutRequest,
    UpiCheckoutRequest,
)
from src.billing.stock_step import deduct_stock_for_bill
from src.catalog.models import Product, SellingOption
from src.customers.models import Customer
from src.customers.schemas import CustomerInput
from src.customers.service import CustomerService
from src.inventory.models import InventoryLedgerEntry
from src.orders import committed, models, notifications
from src.orders.actions import ActionResult, load_response, run_action
from src.orders.schemas import (
    OrderListResponse,
    OrderResponse,
    OrderSummary,
    PackRequest,
    PayOrderRequestCash,
    PayOrderRequestCredit,
    PayOrderRequestUpi,
    PlaceOrderRequest,
    Shortage,
)
from src.orders.views import customer_view
from src.shared.errors import (
    DeliveryAddressRequiredException,
    EmptyOrderException,
    InvalidFixedQuantityException,
    InvalidPackedQuantityException,
    InvalidPackLinesException,
    NothingPackedException,
    OrderNotFoundException,
    ProductInactiveException,
    SellingOptionInactiveException,
    StoreNotFoundException,
    ValidationException,
)
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.shared.security import normalize_phone_number
from src.shared.transaction_locks import acquire_text_advisory_locks
from src.stores.dependencies import TenantContext
from src.stores.models import Store

ORDER_STATUSES = frozenset(
    {
        "placed",
        "accepted",
        "declined",
        "cancelled",
        "packed",
        "out_for_delivery",
        "ready_for_pickup",
        "completed",
        "returned",
    }
)
OPEN_STATUSES = ("placed", "accepted", "packed", "out_for_delivery", "ready_for_pickup")


def _encode_cursor(created_at: datetime, order_id: uuid.UUID) -> str:
    raw = f"{created_at.isoformat()}|{order_id}".encode()
    return base64.urlsafe_b64encode(raw).decode().rstrip("=")


def _decode_cursor(cursor: str) -> tuple[datetime, uuid.UUID]:
    try:
        raw = base64.urlsafe_b64decode(cursor + "=" * (-len(cursor) % 4)).decode()
        created_at, order_id = raw.split("|", 1)
        return datetime.fromisoformat(created_at), uuid.UUID(order_id)
    except Exception as err:
        raise ValidationException("Invalid order cursor", code="invalid_cursor") from err


async def _customer_for(db: AsyncSession, store_id: uuid.UUID, phone: str, name: str) -> Customer:
    """The store's customer for this phone. An existing customer keeps the name the shop
    already has (a phone-number placeholder is replaced by a real name); a new one is
    named from the chat, or by the phone number."""
    normalized = normalize_phone_number(phone)
    # the same lock the customer upsert takes, so a counter saving this phone right now
    # finishes first and its name is the one we see
    await acquire_text_advisory_locks(db, [f"customer:{store_id}:{normalized}"])
    existing = await db.scalar(
        select(Customer).where(Customer.store_id == store_id, Customer.phone_number == normalized)
    )
    if existing is None:
        return await CustomerService.upsert_for_checkout(
            db, store_id=store_id, phone_number=phone, display_name=name.strip() or normalized
        )
    if existing.display_name == existing.phone_number and name.strip():
        existing.display_name = name.strip()
        existing.updated_at = utc_now()
    return existing


async def _customer_id(db: AsyncSession, store_id: uuid.UUID, phone: str) -> uuid.UUID | None:
    return await db.scalar(
        select(Customer.id).where(
            Customer.store_id == store_id,
            Customer.phone_number == normalize_phone_number(phone),
        )
    )


async def _lock_products(
    db: AsyncSession, store_id: uuid.UUID, product_ids: set[uuid.UUID]
) -> dict[uuid.UUID, Product]:
    """Lock product rows in ascending id order, the order every stock writer uses."""
    if not product_ids:
        return {}
    rows = await db.scalars(
        select(Product)
        .where(Product.store_id == store_id, Product.id.in_(sorted(product_ids)))
        .order_by(Product.id)
        .with_for_update()
    )
    return {product.id: product for product in rows.all()}


async def _order_bill(db: AsyncSession, store_id: uuid.UUID, order: models.Order) -> Bill:
    """The order's bill, locked. Every state that pays or returns has one."""
    bill = None
    if order.bill_id is not None:
        bill = await db.scalar(
            select(Bill)
            .where(Bill.id == order.bill_id, Bill.store_id == store_id)
            .options(selectinload(Bill.lines), selectinload(Bill.settlement))
            .with_for_update()
        )
    if bill is None:
        raise OrderNotFoundException("The order's bill was not found")
    return bill


class OrderService:
    @staticmethod
    async def place(
        db: AsyncSession,
        *,
        store_id: uuid.UUID,
        request: PlaceOrderRequest,
        whatsapp_connection_id: uuid.UUID | None = None,
    ) -> models.Order:
        """Create a placed order (flushes, does not commit). Prices are today's."""
        if not request.lines:
            raise EmptyOrderException()
        address = (request.delivery_address or "").strip() or None
        if request.fulfilment == "delivery" and address is None:
            raise DeliveryAddressRequiredException()

        # NO KEY UPDATE: serialises order numbers without conflicting with the key-share
        # locks that inserts referencing the store take (chat rows, idempotency records).
        store = await db.scalar(
            select(Store).where(Store.id == store_id).with_for_update(key_share=True)
        )
        if store is None:
            raise StoreNotFoundException()
        number = (
            await db.scalar(
                select(func.coalesce(func.max(models.Order.number), 0)).where(
                    models.Order.store_id == store_id
                )
            )
            or 0
        ) + 1

        products = {
            product.id: product
            for product in await db.scalars(
                select(Product).where(
                    Product.store_id == store_id,
                    Product.id.in_([line.product_id for line in request.lines]),
                )
            )
        }
        options = {
            option.id: option
            for option in await db.scalars(
                select(SellingOption).where(
                    SellingOption.store_id == store_id,
                    SellingOption.id.in_([line.selling_option_id for line in request.lines]),
                )
            )
        }
        priced: list[tuple[int, Product, SellingOption, int]] = []
        for line in request.lines:
            product = products.get(line.product_id)
            if product is None or not product.is_active:
                raise ProductInactiveException()
            option = options.get(line.selling_option_id)
            if option is None or not option.is_active or option.product_id != product.id:
                raise SellingOptionInactiveException()
            if option.kind == "fixed" and line.base_quantity % option.base_units_per_input_unit:
                raise InvalidFixedQuantityException()
            line_total = price_for_base_quantity(
                base_quantity=line.base_quantity,
                price_paise=option.price_paise,
                priced_base_quantity=option.priced_base_quantity,
            )
            priced.append((line.base_quantity, product, option, line_total))

        customer = await _customer_for(db, store_id, request.customer_phone, request.customer_name)
        order = models.Order(
            store_id=store_id,
            number=number,
            customer_id=customer.id,
            conversation_id=request.conversation_id,
            whatsapp_connection_id=whatsapp_connection_id,
            status="placed",
            fulfilment=request.fulfilment,
            delivery_address=address if request.fulfilment == "delivery" else None,
            payment_method="cod",
            placed_total_paise=sum(item[3] for item in priced),
            version=1,
        )
        db.add(order)
        await db.flush()
        for position, (quantity, product, option, line_total) in enumerate(priced):
            db.add(
                models.OrderLine(
                    store_id=store_id,
                    order_id=order.id,
                    product_id=product.id,
                    selling_option_id=option.id,
                    product_name=product.name,
                    selling_option_label=option.label,
                    selling_option_kind=option.kind,
                    product_base_unit=product.base_unit,
                    base_units_per_input_unit=option.base_units_per_input_unit,
                    base_quantity=quantity,
                    unit_price_paise=option.price_paise,
                    priced_base_quantity=option.priced_base_quantity,
                    line_total_paise=line_total,
                    position=position,
                )
            )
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
        return await load_response(db, tenant.store_id, order_id)

    @staticmethod
    async def list(
        db: AsyncSession,
        tenant: TenantContext,
        statuses: builtins.list[str] | None,
        limit: int,
        cursor: str | None,
    ) -> OrderListResponse:
        """Oldest first, so the orders waiting longest are on top."""
        unknown = set(statuses or []) - ORDER_STATUSES
        if unknown:
            raise ValidationException(
                "Unknown order status", details={"status": sorted(unknown)}, code="invalid_status"
            )
        stmt = (
            select(models.Order)
            .where(models.Order.store_id == tenant.store_id)
            .options(selectinload(models.Order.lines), selectinload(models.Order.customer))
            .order_by(models.Order.created_at.asc(), models.Order.id.asc())
            .limit(limit + 1)
        )
        if statuses:
            stmt = stmt.where(models.Order.status.in_(statuses))
        if cursor:
            after_time, after_id = _decode_cursor(cursor)
            stmt = stmt.where(
                (models.Order.created_at > after_time)
                | ((models.Order.created_at == after_time) & (models.Order.id > after_id))
            )
        rows = (await db.scalars(stmt)).all()
        page = rows[:limit]
        bill_ids = [order.bill_id for order in page if order.bill_id is not None]
        bill_details: dict[uuid.UUID, tuple[int, str | None, str | None]] = {}
        if bill_ids:
            details = await db.execute(
                select(Bill.id, Bill.total_paise, BillSettlement.method, BillSettlement.status)
                .outerjoin(BillSettlement, BillSettlement.bill_id == Bill.id)
                .where(Bill.id.in_(bill_ids), Bill.store_id == tenant.store_id)
            )
            bill_details = {
                bill_id: (total, method, status) for bill_id, total, method, status in details.all()
            }
        items = [
            OrderSummary(
                id=order.id,
                number=order.number,
                status=order.status,
                fulfilment=order.fulfilment,
                delivery_address=order.delivery_address,
                payment_method=order.payment_method,
                customer=customer_view(order),
                placed_total_paise=order.placed_total_paise,
                bill_id=order.bill_id,
                bill_total_paise=bill_details[order.bill_id][0]
                if order.bill_id in bill_details
                else None,
                settlement_method=bill_details[order.bill_id][1]
                if order.bill_id in bill_details
                else None,
                settlement_status=bill_details[order.bill_id][2]
                if order.bill_id in bill_details
                else None,
                status_reason=order.status_reason,
                version=order.version,
                created_at=order.created_at,
                updated_at=order.updated_at,
                line_count=len(order.lines),
            )
            for order in page
        ]
        next_cursor = (
            _encode_cursor(page[-1].created_at, page[-1].id) if len(rows) > limit else None
        )
        return OrderListResponse(items=items, next_cursor=next_cursor)

    @staticmethod
    async def open_orders_for(
        db: AsyncSession, *, store_id: uuid.UUID, customer_phone: str
    ) -> builtins.list[models.Order]:
        """The customer's orders still in progress, oldest first (for "Track order")."""
        customer_id = await _customer_id(db, store_id, customer_phone)
        if customer_id is None:
            return []
        rows = await db.scalars(
            select(models.Order)
            .where(
                models.Order.store_id == store_id,
                models.Order.customer_id == customer_id,
                models.Order.status.in_(OPEN_STATUSES),
            )
            .order_by(models.Order.created_at.asc(), models.Order.id.asc())
        )
        return builtins.list(rows.all())

    @staticmethod
    async def recent_completed_for(
        db: AsyncSession, *, store_id: uuid.UUID, customer_phone: str, limit: int = 5
    ) -> builtins.list[models.Order]:
        """The customer's completed orders, newest first (for "Past orders")."""
        customer_id = await _customer_id(db, store_id, customer_phone)
        if customer_id is None:
            return []
        rows = await db.scalars(
            select(models.Order)
            .where(
                models.Order.store_id == store_id,
                models.Order.customer_id == customer_id,
                models.Order.status == "completed",
            )
            .order_by(models.Order.created_at.desc(), models.Order.id.desc())
            .limit(limit)
        )
        return builtins.list(rows.all())

    @staticmethod
    async def accept(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            required: dict[uuid.UUID, int] = defaultdict(int)
            names: dict[uuid.UUID, str] = {}
            for line in order.lines:
                required[line.product_id] += line.base_quantity
                names[line.product_id] = line.product_name
            products = await _lock_products(db, tenant.store_id, set(required))
            committed_elsewhere = await committed.committed_by_product(
                db, store_id=tenant.store_id, product_ids=required, exclude_order_id=order.id
            )
            shortages = []
            for product_id, quantity in required.items():
                product = products.get(product_id)
                stock = product.stock_base_quantity if product is not None else 0
                available = stock - committed_elsewhere.get(product_id, 0)
                if available < quantity:
                    shortages.append(
                        Shortage(
                            product_id=product_id,
                            product_name=names[product_id],
                            required=quantity,
                            available=available,
                        )
                    )
            return ActionResult(shortages=shortages, stock_changed=True)

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="accept",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body=None,
            apply=apply,
        )

    @staticmethod
    async def decline(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        remark: str,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            return ActionResult(remark=remark)

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="decline",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body={"remark": remark},
            apply=apply,
        )

    @staticmethod
    async def cancel(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        remark: str,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            # cancelling an accepted order releases its committed stock
            return ActionResult(remark=remark, stock_changed=order.status == "accepted")

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="cancel",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body={"remark": remark},
            apply=apply,
        )

    @staticmethod
    async def pack(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request: PackRequest,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            # 1. checks that need no stock
            by_id = {line.id: line for line in order.lines}
            requested = [entry.order_line_id for entry in request.lines]
            if len(requested) != len(set(requested)) or set(requested) != set(by_id):
                raise InvalidPackLinesException()
            extras: dict[uuid.UUID, int] = defaultdict(int)
            first_extra_line: dict[uuid.UUID, uuid.UUID] = {}
            for entry in request.lines:
                line = by_id[entry.order_line_id]
                packed = entry.packed_base_quantity
                reason = None
                if packed > 0 and entry.confirmed_by is None:
                    reason = "confirmed_by_required"
                elif line.selling_option_kind == "fixed":
                    if packed % line.base_units_per_input_unit:
                        reason = "not_whole_packs"
                    elif packed > line.base_quantity:
                        reason = "over_ordered"
                elif packed > line.base_quantity:
                    extras[line.product_id] += packed - line.base_quantity
                    first_extra_line.setdefault(line.product_id, line.id)
                if reason is not None:
                    raise InvalidPackedQuantityException(
                        details={"order_line_id": str(line.id), "reason": reason}
                    )
            if all(entry.packed_base_quantity == 0 for entry in request.lines):
                raise NothingPackedException()

            # 2-3. locks in one order: (order) -> store -> every product ascending
            bill_number = await next_bill_number(db, tenant.store_id)
            products = await _lock_products(
                db, tenant.store_id, {line.product_id for line in order.lines}
            )

            # 4. a loose extra may only take stock nobody has committed
            if extras:
                committed_now = await committed.committed_by_product(
                    db, store_id=tenant.store_id, product_ids=extras
                )
                for product_id, extra in extras.items():
                    product = products.get(product_id)
                    stock = product.stock_base_quantity if product is not None else 0
                    if extra > stock - committed_now.get(product_id, 0):
                        raise InvalidPackedQuantityException(
                            details={
                                "order_line_id": str(first_extra_line[product_id]),
                                "reason": "over_available",
                            }
                        )

            # 5. the bill, from what was packed, at the order's prices
            bill_lines = []
            for entry in request.lines:
                line = by_id[entry.order_line_id]
                line.packed_base_quantity = entry.packed_base_quantity
                line.confirmed_by = entry.confirmed_by if entry.packed_base_quantity else None
                if not entry.packed_base_quantity:
                    continue
                bill_lines.append(
                    BillLine(
                        store_id=tenant.store_id,
                        product_id=line.product_id,
                        selling_option_id=line.selling_option_id,
                        product_name=line.product_name,
                        selling_option_label=line.selling_option_label,
                        selling_option_kind=line.selling_option_kind,
                        product_base_unit=line.product_base_unit,
                        base_units_per_input_unit=line.base_units_per_input_unit,
                        base_quantity=entry.packed_base_quantity,
                        unit_price_paise=line.unit_price_paise,
                        priced_base_quantity=line.priced_base_quantity,
                        line_total_paise=price_for_base_quantity(
                            base_quantity=entry.packed_base_quantity,
                            price_paise=line.unit_price_paise,
                            priced_base_quantity=line.priced_base_quantity,
                        ),
                    )
                )
            bill = Bill(
                store_id=tenant.store_id,
                number=bill_number,
                status="awaiting_payment",
                creator_user_id=tenant.user_id,
                version=1,
                total_paise=sum(item.line_total_paise for item in bill_lines),
                lines=bill_lines,
            )
            db.add(bill)
            await db.flush()

            # 6. stock leaves the shelf, exactly once
            await deduct_stock_for_bill(
                db,
                store_id=tenant.store_id,
                actor_user_id=tenant.user_id,
                bill=bill,
                allow_negative=False,
            )
            order.bill_id = bill.id
            return ActionResult(stock_changed=True)

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="pack",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body=request.model_dump(mode="json"),
            apply=apply,
        )

    @staticmethod
    async def hand_over(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            return ActionResult()

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="hand_over",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body=None,
            apply=apply,
        )

    @staticmethod
    async def pay(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request: PayOrderRequestCash | PayOrderRequestUpi | PayOrderRequestCredit,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            bill = await _order_bill(db, tenant.store_id, order)
            checkout: CheckoutRequest
            if isinstance(request, PayOrderRequestCash):
                checkout = CashCheckoutRequest(
                    method="cash", amount_tendered_paise=request.amount_tendered_paise
                )
            elif isinstance(request, PayOrderRequestUpi):
                checkout = UpiCheckoutRequest(
                    method="upi", upi_confirmation="manual", upi_reference=request.upi_reference
                )
            else:
                checkout = CreditCheckoutRequest(
                    method="credit",
                    customer=CustomerInput(
                        phone_number=order.customer.phone_number,
                        display_name=order.customer.display_name,
                    ),
                    credit_due_date=request.credit_due_date,
                    note=request.note,
                )
            await validate_settlement(
                db,
                store_id=tenant.store_id,
                request=checkout,
                total_paise=bill.total_paise,
                customer=order.customer,
            )
            await record_settlement(
                db,
                store_id=tenant.store_id,
                actor_user_id=tenant.user_id,
                bill=bill,
                request=checkout,
                customer=order.customer,
                total_paise=bill.total_paise,
            )
            return ActionResult()

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="pay",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body=request.model_dump(mode="json"),
            apply=apply,
        )

    @staticmethod
    async def return_order(
        db: AsyncSession,
        tenant: TenantContext,
        order_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        remark: str,
    ) -> OrderResponse:
        async def apply(order: models.Order) -> ActionResult:
            bill = await _order_bill(db, tenant.store_id, order)
            returned: dict[uuid.UUID, int] = defaultdict(int)
            for line in bill.lines:
                returned[line.product_id] += line.base_quantity
            products = await _lock_products(db, tenant.store_id, set(returned))
            for product_id, quantity in sorted(returned.items()):
                product = products[product_id]
                product.stock_base_quantity += quantity
                product.version += 1
                db.add(
                    InventoryLedgerEntry(
                        store_id=tenant.store_id,
                        product_id=product_id,
                        type="return",
                        delta_base_quantity=quantity,
                        bill_id=bill.id,
                        actor_user_id=tenant.user_id,
                        reason=f"Returned order #{order.number}",
                    )
                )
            bill.status = "cancelled"
            bill.version += 1
            return ActionResult(remark=remark, stock_changed=True)

        return await run_action(
            db,
            tenant,
            order_id=order_id,
            action="return",
            expected_version=expected_version,
            idempotency_key=idempotency_key,
            body={"remark": remark},
            apply=apply,
        )
