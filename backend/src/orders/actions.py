"""The one path every order action takes.

Claim the idempotency key, lock the order, check its version and the transition, apply
the action, then bump the version, record the event, notify, build the response (bill
total included) and commit. Each action supplies only the ``apply`` step, so these
guarantees are written once.
"""

import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import raiseload, selectinload

from src.billing.models import Bill, BillSettlement
from src.identity.models import User
from src.orders import committed, notifications, states
from src.orders.models import Order, OrderEvent
from src.orders.schemas import OrderResponse, Shortage
from src.orders.views import to_order_response
from src.shared.errors import OrderNotFoundException, VersionConflictException
from src.shared.idempotency import ScopedIdempotency
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.sync.revisions import flush_sync_changes, mark_sync_changed

# action name -> path segment of its route
_ROUTE_SEGMENT = {"hand_over": "hand-over"}


@dataclass
class ActionResult:
    remark: str | None = None  # stored as the order's status_reason and on the event
    shortages: list[Shortage] = field(default_factory=list)
    stock_changed: bool = False  # committed or deducted stock moved: phones re-sync stock


Apply = Callable[[Order], Awaitable[ActionResult]]


async def load_response(
    db: AsyncSession, store_id: uuid.UUID, order_id: uuid.UUID
) -> OrderResponse:
    """The order as the API shows it: lines with available stock, events, bill total."""
    order = await db.scalar(
        select(Order)
        .where(Order.id == order_id, Order.store_id == store_id)
        .options(
            selectinload(Order.lines), selectinload(Order.events), selectinload(Order.customer)
        )
        .execution_options(populate_existing=True)
    )
    if order is None:
        raise OrderNotFoundException()
    available = await committed.available_by_product(
        db, store_id=store_id, product_ids=[line.product_id for line in order.lines]
    )
    bill_total = None
    settlement_method = None
    settlement_status = None
    if order.bill_id is not None:
        row = (
            await db.execute(
                select(Bill.total_paise, BillSettlement.method, BillSettlement.status)
                .outerjoin(BillSettlement, BillSettlement.bill_id == Bill.id)
                .where(Bill.id == order.bill_id, Bill.store_id == store_id)
            )
        ).one_or_none()
        if row is not None:
            bill_total, settlement_method, settlement_status = row
    actor_ids = {event.actor_user_id for event in order.events if event.actor_user_id}
    actor_names = {}
    if actor_ids:
        actor_rows = await db.execute(
            select(User.id, User.display_name).where(User.id.in_(actor_ids))
        )
        actor_names = dict(actor_rows.all())
    return to_order_response(
        order, available, bill_total, settlement_method, settlement_status, actor_names
    )


async def run_action(
    db: AsyncSession,
    tenant: TenantContext,
    *,
    order_id: uuid.UUID,
    action: str,
    expected_version: int,
    idempotency_key: uuid.UUID,
    body: dict[str, Any] | None,
    apply: Apply,
) -> OrderResponse:
    claim = await ScopedIdempotency.claim(
        db,
        scope_type="store_user",
        scope_id=f"{tenant.store_id}:{tenant.user_id}",
        http_method="POST",
        route_template=f"/api/v1/orders/{{order_id}}/{_ROUTE_SEGMENT.get(action, action)}",
        idempotency_key=idempotency_key,
        request_hash=canonical_request_hash(
            path_params={"order_id": order_id},
            body=body,
            preconditions={"if_match": expected_version},
        ),
        user_id=tenant.user_id,
        store_id=tenant.store_id,
    )
    if not claim.is_owner:
        return OrderResponse.model_validate_json(claim.response_body or "{}")

    order = await db.scalar(
        select(Order)
        .where(Order.id == order_id, Order.store_id == tenant.store_id)
        .options(raiseload(Order.events))  # history is read once, by load_response
        .with_for_update()
    )
    if order is None:
        raise OrderNotFoundException()
    if order.version != expected_version:
        raise VersionConflictException(details={"current_version": order.version})
    from_status = order.status
    to_status = states.next_status(order.status, order.fulfilment, action)

    result = await apply(order)

    order.status = to_status
    if result.remark is not None:
        order.status_reason = result.remark
    order.version += 1
    event = OrderEvent(
        store_id=tenant.store_id,
        order_id=order.id,
        from_status=from_status,
        to_status=to_status,
        action=action,
        actor_user_id=tenant.user_id,
        remark=result.remark,
    )
    db.add(event)
    await db.flush()
    await notifications.order_status_changed(db, order=order, event=event)
    if result.stock_changed:
        mark_sync_changed(db, tenant.store_id, "stock")

    response = await load_response(db, tenant.store_id, order.id)
    response.shortages = result.shortages
    await ScopedIdempotency.complete(
        db, claim=claim, response_code=200, response_body=response.model_dump_json()
    )
    await flush_sync_changes(db)
    await db.commit()
    return response
