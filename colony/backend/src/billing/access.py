"""The books are for people with the money permission. A resident sees their own flat's."""

from uuid import UUID

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access
from src.properties.models import Society, SocietyCounter
from src.shared.errors import NotFound


def require_flat_money(access: Access, flat_id: UUID) -> None:
    stay = access.home_in(flat_id)
    if not access.can("money") and not (stay and stay.sees_bills):
        raise NotFound("flat_not_found", "Flat not found")


async def lock_books(db: AsyncSession, society_id: UUID) -> None:
    """One change to a society's bills at a time. Gate entries are not held up by it."""
    await db.execute(
        select(Society.id).where(Society.id == society_id).with_for_update(key_share=True)
    )


async def next_numbers(db: AsyncSession, society_id: UUID, name: str, count: int = 1) -> int:
    """Reserve ``count`` running numbers and return the first. Locked until commit."""
    row = insert(SocietyCounter).values(society_id=society_id, name=name, last_value=count)
    last = await db.scalar(
        row.on_conflict_do_update(
            index_elements=[SocietyCounter.society_id, SocietyCounter.name],
            set_={"last_value": SocietyCounter.last_value + count},
        ).returning(SocietyCounter.last_value)
    )
    return (last or count) - count + 1
