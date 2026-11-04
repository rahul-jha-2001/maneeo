"""Per-store bill number allocation.

The store row is locked ``FOR NO KEY UPDATE`` so concurrent bill creation in one store
serializes and numbers stay unique without gaps from aborted allocations. NO KEY UPDATE,
unlike FOR UPDATE, does not conflict with the key-share locks that inserts referencing the
store take (idempotency records, orders), which would otherwise deadlock.
"""

import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill
from src.shared.errors import NotFoundException
from src.stores.models import Store


async def next_bill_number(db: AsyncSession, store_id: uuid.UUID) -> int:
    store = await db.scalar(
        select(Store).where(Store.id == store_id).with_for_update(key_share=True)
    )
    if not store:
        raise NotFoundException("Store not found")

    max_num = await db.scalar(
        select(func.coalesce(func.max(Bill.number), 0)).where(Bill.store_id == store_id)
    )
    return (max_num or 0) + 1
