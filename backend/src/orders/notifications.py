from sqlalchemy.ext.asyncio import AsyncSession

from src.orders.models import Order, OrderEvent


async def order_status_changed(db: AsyncSession, *, order: Order, event: OrderEvent) -> None:
    """No-op notification seam in release 1.

    Release 2 writes the outbox (chat_messages rows) here.
    """
    return None
