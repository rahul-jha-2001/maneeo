"""Which flats a bill is for."""

from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.schemas import Audience, BillableFlat
from src.gate.common import flat_labels, require_flats
from src.properties.models import Block, Flat
from src.shared.errors import NotFound


async def check_audience(db: AsyncSession, society_id: UUID, who: Audience) -> None:
    await require_flats(db, society_id, [*who.flat_ids, *who.excluded_flat_ids])
    blocks = await db.scalars(
        select(Block.id).where(Block.society_id == society_id, Block.id.in_(who.block_ids))
    )
    if set(who.block_ids) - set(blocks):
        raise NotFound("block_not_found", "Block not found")


async def flats_in(db: AsyncSession, society_id: UUID, who: Audience) -> set[UUID]:
    """Worked out each time, so a flat added to a chosen block later is included."""
    rows = await db.execute(
        select(Flat.id, Flat.block_id).where(
            Flat.society_id == society_id, Flat.is_active.is_(True)
        )
    )
    return {flat_id for flat_id, block_id in rows if _included(who, flat_id, block_id)}


def _included(who: Audience, flat_id: UUID, block_id: UUID | None) -> bool:
    if flat_id in who.excluded_flat_ids:
        return False
    return who.scope == "all" or flat_id in who.flat_ids or block_id in who.block_ids


async def billable_flats(db: AsyncSession, society_id: UUID) -> list[BillableFlat]:
    labels = await flat_labels(db, society_id)
    rows = await db.execute(
        select(Flat.id, Block.id, Block.name)
        .outerjoin(Block, Block.id == Flat.block_id)
        .where(Flat.society_id == society_id)
    )
    blocks = {flat_id: (block_id, name) for flat_id, block_id, name in rows}
    return [
        BillableFlat(flat_id=i, flat=label, block_id=blocks[i][0], block=blocks[i][1])
        for i, label in labels.items()
    ]
