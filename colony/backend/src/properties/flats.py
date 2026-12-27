"""Blocks and flats."""

import re
from collections import defaultdict
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.access import Access
from src.properties.common import audit, flat_label, flush_unique
from src.properties.models import Block, Flat, FlatUser, Vehicle
from src.properties.parking import list_slots
from src.properties.schemas import (
    BlockIn,
    FlatDetail,
    FlatIn,
    FlatOut,
    FlatPatch,
    FlatUserOut,
    PersonRef,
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


async def _block_name(db: AsyncSession, society_id: UUID, block_id: UUID | None) -> str | None:
    if block_id is None:
        return None
    name = await db.scalar(
        select(Block.name).where(Block.society_id == society_id, Block.id == block_id)
    )
    if name is None:
        raise NotFound("block_not_found", "Block not found")
    return name


async def find_flat(
    db: AsyncSession, society_id: UUID, flat_id: UUID, *, lock: bool = False
) -> Flat:
    query = select(Flat).where(Flat.society_id == society_id, Flat.id == flat_id)
    flat = await db.scalar(query.with_for_update() if lock else query)
    if flat is None:
        raise NotFound("flat_not_found", "Flat not found")
    return flat


def _flat_out(flat: Flat, block: str | None, residents: list[PersonRef]) -> FlatOut:
    return FlatOut(
        id=flat.id,
        block_id=flat.block_id,
        label=flat_label(block, flat.number),
        number=flat.number,
        floor=flat.floor,
        area_sqft=flat.area_sqft,
        flat_type=flat.flat_type,
        is_active=flat.is_active,
        residents=residents,
    )


async def _residents(
    db: AsyncSession, society_id: UUID, flat_id: UUID | None = None
) -> defaultdict[UUID, list[PersonRef]]:
    query = (
        select(FlatUser.flat_id, User.id, User.display_name)
        .join(User, User.id == FlatUser.user_id)
        .where(
            FlatUser.society_id == society_id,
            FlatUser.status == "active",
            FlatUser.lives_here.is_(True),
        )
    )
    if flat_id is not None:
        query = query.where(FlatUser.flat_id == flat_id)
    people: defaultdict[UUID, list[PersonRef]] = defaultdict(list)
    for row in await db.execute(query.order_by(FlatUser.created_at, User.display_name)):
        people[row.flat_id].append(PersonRef(id=row.id, name=row.display_name))
    return people


async def list_flats(
    db: AsyncSession, access: Access, block_id: UUID | None, q: str | None
) -> list[FlatOut]:
    """Someone with a block role gets the flats of their blocks."""
    society_id = access.society.id
    query = (
        select(Flat, Block.name, Block.sort_order)
        .outerjoin(Block, Block.id == Flat.block_id)
        .where(Flat.society_id == society_id)
    )
    if not access.can("see_people"):
        query = query.where(Flat.block_id.in_(access.blocks_for("see_people")))
    if block_id is not None:
        query = query.where(Flat.block_id == block_id)
    rows = sorted(
        await db.execute(query),
        key=lambda row: (row.sort_order or 0, row.name or "", natural_key(row.Flat.number)),
    )
    people = await _residents(db, society_id)
    flats = [_flat_out(row.Flat, row.name, people.get(row.Flat.id, [])) for row in rows]
    needle = (q or "").strip().casefold()
    if not needle:
        return flats
    return [
        flat
        for flat in flats
        if any(
            needle in text.casefold() for text in (flat.label, *(p.name for p in flat.residents))
        )
    ]


async def create_flat(db: AsyncSession, access: Access, body: FlatIn) -> FlatOut:
    block = await _block_name(db, access.society.id, body.block_id)
    flat = Flat(society_id=access.society.id, **body.model_dump())
    db.add(flat)
    await flush_unique(db, "flat_exists", "This flat already exists")
    fields = sorted(body.model_dump(exclude_none=True))
    audit(db, access, "flat.created", "flat", flat.id, fields=fields)
    return _flat_out(flat, block, [])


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
    block = await _block_name(db, access.society.id, flat.block_id)
    people = await _residents(db, access.society.id, flat.id)
    return _flat_out(flat, block, people.get(flat.id, []))


async def flat_detail(db: AsyncSession, access: Access, flat_id: UUID) -> FlatDetail:
    society_id = access.society.id
    flat = await find_flat(db, society_id, flat_id)
    sees_past = access.can_in("see_people", flat.block_id)
    if not sees_past and flat_id not in access.flat_ids:
        raise NotFound("flat_not_found", "Flat not found")
    people = (
        select(FlatUser, User)
        .join(User, User.id == FlatUser.user_id)
        .where(FlatUser.society_id == society_id, FlatUser.flat_id == flat_id)
    )
    if not sees_past:
        people = people.where(FlatUser.status == "active")
    vehicles = await db.scalars(
        select(Vehicle)
        .where(Vehicle.society_id == society_id, Vehicle.flat_id == flat_id)
        .order_by(Vehicle.number)
    )
    block = await _block_name(db, society_id, flat.block_id)
    residents = await _residents(db, society_id, flat_id)
    return FlatDetail(
        **_flat_out(flat, block, residents.get(flat_id, [])).model_dump(),
        people=[
            FlatUserOut.of(row.FlatUser, row.User)
            for row in await db.execute(people.order_by(FlatUser.created_at, User.display_name))
        ],
        vehicles=[VehicleOut.model_validate(row) for row in vehicles],
        # A slot out of use has no flat, so these are all in use.
        parking=await list_slots(db, society_id, flat_id),
    )
