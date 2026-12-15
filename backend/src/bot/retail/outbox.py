"""The bot's status outbox: one row per order transition, delivered at least once."""

import uuid

from sqlalchemy import inspect, select, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill
from src.bot.retail.models import BotOutboxEvent
from src.bot.retail.views import to_bot_order
from src.orders.models import Order, OrderEvent
from src.shared.models import utc_now


async def write_status_event(db: AsyncSession, *, order: Order, event: OrderEvent) -> None:
    """Add one outbox row for a transition. The order row has already been flushed."""
    if event.to_status == "placed":
        # The bot confirms placing to the customer itself.
        return

    state = inspect(order)
    if "lines" in state.unloaded or "customer" in state.unloaded:
        loaded = await db.scalar(
            select(Order)
            .where(Order.id == order.id)
            .options(selectinload(Order.lines), selectinload(Order.customer))
            .execution_options(populate_existing=True)
        )
        if loaded is not None:
            order = loaded

    bill_total = None
    if order.bill_id is not None:
        bill_total = await db.scalar(select(Bill.total_paise).where(Bill.id == order.bill_id))

    db.add(
        BotOutboxEvent(
            store_id=order.store_id,
            order_id=order.id,
            whatsapp_connection_id=order.whatsapp_connection_id,
            customer_phone=order.customer.phone_number,
            kind="order_status",
            payload={
                "event": {
                    "from_status": event.from_status,
                    "to_status": event.to_status,
                    "remark": event.remark,
                },
                "order": to_bot_order(order, bill_total).model_dump(mode="json"),
            },
        )
    )


async def pending_events(db: AsyncSession, store_id: uuid.UUID, limit: int) -> list[BotOutboxEvent]:
    rows = await db.scalars(
        select(BotOutboxEvent)
        .where(
            BotOutboxEvent.store_id == store_id,
            BotOutboxEvent.delivered_at.is_(None),
        )
        .order_by(BotOutboxEvent.id.asc())
        .limit(limit)
    )
    return list(rows.all())


async def ack_events(db: AsyncSession, store_id: uuid.UUID, ids: list[int]) -> int:
    """Mark this store's undelivered events delivered; other ids are ignored."""
    if not ids:
        return 0
    result = await db.execute(
        update(BotOutboxEvent)
        .where(
            BotOutboxEvent.store_id == store_id,
            BotOutboxEvent.id.in_(ids),
            BotOutboxEvent.delivered_at.is_(None),
        )
        .values(delivered_at=utc_now())
        .returning(BotOutboxEvent.id)
    )
    return len(result.all())
