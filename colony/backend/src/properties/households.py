"""A household is an owner or tenant living in a flat, with the family they live with."""

from datetime import date
from uuid import UUID

from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Flat, Occupancy, Vehicle


async def head_of_household(db: AsyncSession, society_id: UUID, flat_id: UUID) -> UUID | None:
    """The owner or tenant who most recently began living in the flat."""
    return await db.scalar(
        select(Occupancy.id)
        .where(
            Occupancy.society_id == society_id,
            Occupancy.flat_id == flat_id,
            Occupancy.status != "ended",
            Occupancy.lives_here.is_(True),
            Occupancy.relation != "family",
        )
        .order_by(Occupancy.starts_on.desc(), Occupancy.created_at.desc())
        .limit(1)
    )


async def close_household(db: AsyncSession, head: Occupancy, ends_on: date) -> None:
    """Call after ``head`` stops living in the flat: their family's access ends with them.

    When nobody else lives there, the flat's vehicles go too, so the next household
    never sees them.
    """
    if head.relation == "family":
        return
    await db.execute(select(Flat.id).where(Flat.id == head.flat_id).with_for_update())
    await db.flush()
    await db.execute(
        update(Occupancy)
        .where(Occupancy.household_of_id == head.id, Occupancy.status != "ended")
        .values(status="ended", ends_on=func.greatest(Occupancy.starts_on, ends_on))
    )
    if await head_of_household(db, head.society_id, head.flat_id) is None:
        await db.execute(delete(Vehicle).where(Vehicle.flat_id == head.flat_id))
