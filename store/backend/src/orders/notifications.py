from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.retail.outbox import write_status_event
from src.orders.models import Order, OrderEvent


async def order_status_changed(db: AsyncSession, *, order: Order, event: OrderEvent) -> None:
    """Write the bot's status outbox row for this transition.

    Called after the order row is flushed; a ``placed`` event writes nothing because
    the bot confirms placing to the customer itself.
    """
    await write_status_event(db, order=order, event=event)
