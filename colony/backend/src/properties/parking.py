"""Numbered parking places and the flats they are given to."""

from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import flat_labels, natural_key, require_flats
from src.properties.access import Access
from src.properties.common import audit, flush_unique
from src.properties.models import ParkingSlot
from src.properties.schemas import ParkingSlotIn, ParkingSlotOut, ParkingSlotPatch, SlotFlat
from src.shared.errors import Conflict, NotFound

_TAKEN = ("slot_exists", "This parking slot already exists")


async def _outs(
    db: AsyncSession, society_id: UUID, slots: list[ParkingSlot]
) -> list[ParkingSlotOut]:
    labels = await flat_labels(db, society_id, {s.flat_id for s in slots if s.flat_id})
    return [
        ParkingSlotOut.model_validate(
            {
                "id": s.id,
                "number": s.number,
                "kind": s.kind,
                "is_active": s.is_active,
                "flat": SlotFlat(id=s.flat_id, label=labels[s.flat_id]) if s.flat_id else None,
            }
        )
        for s in sorted(slots, key=lambda s: natural_key(s.number))
    ]


async def list_slots(
    db: AsyncSession, society_id: UUID, flat_id: UUID | None = None
) -> list[ParkingSlotOut]:
    """Every slot, or those of one flat."""
    query = select(ParkingSlot).where(ParkingSlot.society_id == society_id)
    if flat_id is not None:
        query = query.where(ParkingSlot.flat_id == flat_id)
    return await _outs(db, society_id, list(await db.scalars(query)))


async def add_slot(db: AsyncSession, access: Access, body: ParkingSlotIn) -> ParkingSlotOut:
    society_id = access.society.id
    if body.flat_id is not None:
        await require_flats(db, society_id, [body.flat_id])
    slot = ParkingSlot(society_id=society_id, **body.model_dump())
    db.add(slot)
    await flush_unique(db, *_TAKEN)
    fields = sorted(body.model_dump(exclude_none=True))
    audit(db, access, "parking_slot.added", "parking_slot", slot.id, fields=fields)
    return (await _outs(db, society_id, [slot]))[0]


async def update_slot(
    db: AsyncSession, access: Access, slot_id: UUID, body: ParkingSlotPatch
) -> ParkingSlotOut:
    society_id = access.society.id
    slot = await db.scalar(
        select(ParkingSlot)
        .where(ParkingSlot.society_id == society_id, ParkingSlot.id == slot_id)
        .with_for_update()
    )
    if slot is None:
        raise NotFound("slot_not_found", "Parking slot not found")
    changes = {
        key: value
        for key, value in body.model_dump(exclude_unset=True).items()
        if value is not None or key == "flat_id"
    }
    if changes.get("flat_id") is not None:
        await require_flats(db, society_id, [changes["flat_id"]])
        if not changes.get("is_active", slot.is_active):
            raise Conflict("slot_inactive", "This parking slot is out of use")
    for key, value in changes.items():
        setattr(slot, key, value)
    if not slot.is_active:
        slot.flat_id = None
    await flush_unique(db, *_TAKEN)
    if changes:
        audit(db, access, "parking_slot.updated", "parking_slot", slot.id, fields=sorted(changes))
    return (await _outs(db, society_id, [slot]))[0]
