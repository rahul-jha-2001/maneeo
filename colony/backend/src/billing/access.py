"""Money is for the admin and the treasurer; the builder's owner may look. A manager may not."""

from uuid import UUID

from fastapi import Depends
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access, get_access
from src.properties.models import Society, SocietyCounter
from src.shared.errors import Forbidden, NotFound


def can_edit(access: Access) -> bool:
    return bool(access.roles & {"admin", "treasurer"})


def can_view(access: Access) -> bool:
    return can_edit(access) or access.org_role == "owner"


def require_money(access: Access = Depends(get_access)) -> Access:
    if not can_edit(access):
        raise Forbidden("money_only", "Only the admin or treasurer can do this")
    return access


def require_money_view(access: Access = Depends(get_access)) -> Access:
    if not can_view(access):
        raise Forbidden("money_only", "Only the admin or treasurer can see this")
    return access


def require_flat_money(access: Access, flat_id: UUID) -> None:
    stay = access.occupancy_for(flat_id)
    if not can_view(access) and not (stay and stay.sees_bills):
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
