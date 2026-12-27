"""Blocks and flats."""

import re
from collections import defaultdict
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access
from src.properties.common import audit, flush_unique
from src.properties.models import Block, Flat, Occupancy, Vehicle
from src.properties.schemas import (
    BlockIn,
    FlatDetail,
    FlatIn,
    FlatOut,
    FlatPatch,
    OccupancyOut,
    VehicleOut,
)
from src.shared.errors import NotFound

_CLEARABLE = {"floor", "area_sqft", "flat_type"}


def natural_key(number: str) -> list[tuple[int, str]]:
    """2 before 10, whatever letters surround them."""
    return [
        (int(part), "") if part.isdecimal() else (-1, part.casefold())
        for part in re.split(r"(\d+)", number)
        if part
    ]


async def list_blocks(db: AsyncSession, society_id: UUID) -> list[Block]:
    return list(
        await db.scalars(
            select(Block)
            .where(Block.society_id == society_id)
            .order_by(Block.sort_order, Block.name)
        )
    )


async def create_block(db: AsyncSession, access: Access, body: BlockIn) -> Block:
    block = Block(society_id=access.society.id, **body.model_dump())
    db.add(block)
    await flush_unique(db, "block_exists", "A block with this name already exists")
    audit(db, access, "block.created", "block", block.id, fields=["name", "sort_order"])
    return block


async def _block(db: AsyncSession, society_id: UUID, block_id: UUID) -> Block:
    block = await db.scalar(
        select(Block).where(Block.society_id == society_id, Block.id == block_id)
    )
    if block is None:
        raise NotFound("block_not_found", "Block not found")
    return block


async def find_flat(
    db: AsyncSession, society_id: UUID, flat_id: UUID, *, lock: bool = False
) -> Flat:
    query = select(Flat).where(Flat.society_id == society_id, Flat.id == flat_id)
    flat = await db.scalar(query.with_for_update() if lock else query)
    if flat is None:
        raise NotFound("flat_not_found", "Flat not found")
    return flat


def _flat_out(flat: Flat, block_name: str, resident_names: list[str]) -> FlatOut:
    return FlatOut(
        id=flat.id,
        block_id=flat.block_id,
        label=f"{block_name}-{flat.number}",
        number=flat.number,
        floor=flat.floor,
        area_sqft=flat.area_sqft,
        flat_type=flat.flat_type,
        is_active=flat.is_active,
        resident_names=resident_names,
    )


async def _resident_names(
    db: AsyncSession, society_id: UUID, flat_id: UUID | None = None
) -> defaultdict[UUID, list[str]]:
    query = select(Occupancy.flat_id, Occupancy.name).where(
        Occupancy.society_id == society_id,
        Occupancy.status != "ended",
        Occupancy.lives_here.is_(True),
    )
    if flat_id is not None:
        query = query.where(Occupancy.flat_id == flat_id)
    names: defaultdict[UUID, list[str]] = defaultdict(list)
    for row in await db.execute(query.order_by(Occupancy.created_at, Occupancy.name)):
        names[row.flat_id].append(row.name)
    return names


async def list_flats(
    db: AsyncSession, society_id: UUID, block_id: UUID | None, q: str | None
) -> list[FlatOut]:
    query = (
        select(Flat, Block.name, Block.sort_order)
        .join(Block, Block.id == Flat.block_id)
        .where(Flat.society_id == society_id)
    )
    if block_id is not None:
        query = query.where(Flat.block_id == block_id)
    rows = sorted(
        await db.execute(query),
        key=lambda row: (row.sort_order, row.name, natural_key(row.Flat.number)),
    )
    names = await _resident_names(db, society_id)
    flats = [_flat_out(row.Flat, row.name, names.get(row.Flat.id, [])) for row in rows]
    needle = (q or "").strip().casefold()
    if not needle:
        return flats
    return [
        flat
        for flat in flats
        if any(needle in text.casefold() for text in (flat.label, *flat.resident_names))
    ]


async def create_flat(db: AsyncSession, access: Access, body: FlatIn) -> FlatOut:
    block = await _block(db, access.society.id, body.block_id)
    flat = Flat(society_id=access.society.id, **body.model_dump())
    db.add(flat)
    await flush_unique(db, "flat_exists", "This flat already exists")
    fields = sorted(body.model_dump(exclude_none=True))
    audit(db, access, "flat.created", "flat", flat.id, fields=fields)
    return _flat_out(flat, block.name, [])


async def update_flat(db: AsyncSession, access: Access, flat_id: UUID, body: FlatPatch) -> FlatOut:
    flat = await find_flat(db, access.society.id, flat_id, lock=True)
    changes = {
        key: value
        for key, value in body.model_dump(exclude_unset=True).items()
        if value is not None or key in _CLEARABLE
    }
    for key, value in changes.items():
        setattr(flat, key, value)
    await flush_unique(db, "flat_exists", "This flat already exists")
    if changes:
        audit(db, access, "flat.updated", "flat", flat.id, fields=sorted(changes))
    block = await _block(db, access.society.id, flat.block_id)
    names = await _resident_names(db, access.society.id, flat.id)
    return _flat_out(flat, block.name, names.get(flat.id, []))


async def flat_detail(db: AsyncSession, access: Access, flat_id: UUID) -> FlatDetail:
    if not access.is_office and flat_id not in access.flat_ids:
        raise NotFound("flat_not_found", "Flat not found")
    society_id = access.society.id
    flat = await find_flat(db, society_id, flat_id)
    block = await _block(db, society_id, flat.block_id)
    people = select(Occupancy).where(
        Occupancy.society_id == society_id, Occupancy.flat_id == flat_id
    )
    if not access.is_office:
        people = people.where(Occupancy.status != "ended")
    vehicles = await db.scalars(
        select(Vehicle)
        .where(Vehicle.society_id == society_id, Vehicle.flat_id == flat_id)
        .order_by(Vehicle.number)
    )
    names = await _resident_names(db, society_id, flat_id)
    return FlatDetail(
        **_flat_out(flat, block.name, names.get(flat_id, [])).model_dump(),
        people=[
            OccupancyOut.model_validate(row)
            for row in await db.scalars(people.order_by(Occupancy.created_at, Occupancy.name))
        ],
        vehicles=[VehicleOut.model_validate(row) for row in vehicles],
    )
