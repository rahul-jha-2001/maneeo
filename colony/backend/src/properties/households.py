"""A household is an owner or tenant living in a flat, with the family they live with."""

from datetime import date
from uuid import UUID

from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import HELP, Flat, FlatUser, Vehicle


async def head_of_household(db: AsyncSession, society_id: UUID, flat_id: UUID) -> UUID | None:
    """The owner or tenant who most recently began living in the flat."""
    return await db.scalar(
        select(FlatUser.id)
        .where(
            FlatUser.society_id == society_id,
            FlatUser.flat_id == flat_id,
            FlatUser.status == "active",
            FlatUser.lives_here.is_(True),
            FlatUser.relation != "family",
        )
        .order_by(FlatUser.starts_on.desc(), FlatUser.created_at.desc())
        .limit(1)
    )


async def close_household(db: AsyncSession, head: FlatUser, ends_on: date) -> None:
    """Call after ``head`` stops living in the flat: their family's access ends with them.

    When nobody else lives there, the flat's vehicles and household help go too, so the next
    household never sees them and the gate stops letting the help in for it.
    """
    if head.relation not in ("owner", "tenant"):
        return
    await db.execute(select(Flat.id).where(Flat.id == head.flat_id).with_for_update())
    await db.flush()
    ended = {"status": "ended", "ends_on": func.greatest(FlatUser.starts_on, ends_on)}
    await db.execute(
        update(FlatUser)
        .where(FlatUser.household_of_id == head.id, FlatUser.status == "active")
        .values(ended)
    )
    if await head_of_household(db, head.society_id, head.flat_id) is None:
        await db.execute(delete(Vehicle).where(Vehicle.flat_id == head.flat_id))
        await db.execute(
            update(FlatUser)
            .where(
                FlatUser.flat_id == head.flat_id,
                FlatUser.status == "active",
                FlatUser.relation.in_(HELP),
            )
            .values(ended)
        )
