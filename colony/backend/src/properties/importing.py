"""Turning a read sheet into blocks, flats and people. Preview and confirm share one plan."""

import asyncio
from dataclasses import dataclass, field
from uuid import UUID, uuid4

from fastapi import UploadFile
from sqlalchemy import exists, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.access import Access
from src.properties.common import audit, flush_unique, society_today
from src.properties.models import Block, Flat, FlatUser, Society
from src.properties.people import find_or_add_many
from src.properties.schemas import (
    ImportPreview,
    ImportProblem,
    ImportResult,
    ImportRow,
)
from src.properties.spreadsheet import Sheet, read_sheet
from src.shared.errors import PayloadTooLarge, Unprocessable

_MAX_BYTES = 2 * 1024 * 1024


@dataclass
class _Person:
    flat_id: UUID
    name: str
    phone: str
    relation: str
    lives_here: bool


@dataclass
class _Plan:
    blocks: list[Block] = field(default_factory=list)
    flats: list[Flat] = field(default_factory=list)
    changes: list[tuple[Flat, ImportRow]] = field(default_factory=list)
    people: list[_Person] = field(default_factory=list)


async def _read(db: AsyncSession, society_id: UUID, file: UploadFile) -> Sheet:
    content = await file.read(_MAX_BYTES + 1)
    if len(content) > _MAX_BYTES:
        raise PayloadTooLarge("file_too_large", "The file must be 2 MB or smaller")
    sheet = await asyncio.to_thread(read_sheet, content)
    # Leaving out the block is only right in a society that has none.
    has_blocks = any(row.block for row in sheet.rows) or await db.scalar(
        select(exists().where(Block.society_id == society_id))
    )
    if has_blocks:
        missing = [row for row in sheet.rows if not row.block]
        sheet.rows = [row for row in sheet.rows if row.block]
        sheet.problems += [
            ImportProblem(row=row.row, column="Block", message="Block is missing")
            for row in missing
        ]
        sheet.problems.sort(key=lambda problem: problem.row)
    return sheet


async def _plan(db: AsyncSession, society_id: UUID, rows: list[ImportRow]) -> _Plan:
    """Nothing here is added to the session."""
    blocks = list(await db.scalars(select(Block).where(Block.society_id == society_id)))
    flats = list(await db.scalars(select(Flat).where(Flat.society_id == society_id)))
    on_flats = {
        (row.flat_id, row.phone)
        for row in await db.execute(
            select(FlatUser.flat_id, User.phone)
            .join(User, User.id == FlatUser.user_id)
            .where(FlatUser.society_id == society_id, FlatUser.status == "active")
        )
    }
    # Hand-typed sheets mix capitals; an exact name still wins over a near one.
    block_names = {b.name.casefold(): b for b in blocks} | {b.name: b for b in blocks}
    flat_numbers: dict[tuple[UUID | None, str], Flat]
    flat_numbers = {(f.block_id, f.number.casefold()): f for f in flats}
    flat_numbers |= {(f.block_id, f.number): f for f in flats}
    next_order = max((b.sort_order for b in blocks), default=0)

    plan = _Plan()
    for row in rows:
        block = block_names.get(row.block) or block_names.get(row.block.casefold())
        if block is None and row.block:
            next_order += 1
            block = Block(id=uuid4(), society_id=society_id, name=row.block, sort_order=next_order)
            block_names[row.block.casefold()] = block
            plan.blocks.append(block)
        block_id = block.id if block else None
        flat = flat_numbers.get((block_id, row.flat)) or flat_numbers.get(
            (block_id, row.flat.casefold())
        )
        if flat is None:
            flat = Flat(
                id=uuid4(),
                society_id=society_id,
                block_id=block_id,
                number=row.flat,
                floor=row.floor,
                area_sqft=row.area_sqft,
            )
            plan.flats.append(flat)
        else:
            plan.changes.append((flat, row))
        for name, phone, relation, lives_here in (
            (row.owner_name, row.owner_phone, "owner", row.tenant_phone is None),
            (row.tenant_name, row.tenant_phone, "tenant", True),
        ):
            if name and phone and (flat.id, phone) not in on_flats:
                plan.people.append(_Person(flat.id, name, phone, relation, lives_here))
    return plan


async def preview_import(db: AsyncSession, access: Access, file: UploadFile) -> ImportPreview:
    sheet = await _read(db, access.society.id, file)
    plan = await _plan(db, access.society.id, sheet.rows)
    return ImportPreview(
        rows=sheet.rows,
        problems=sheet.problems,
        new_blocks=len(plan.blocks),
        new_flats=len(plan.flats),
        new_people=len(plan.people),
    )


def _update_flats(plan: _Plan) -> list[str]:
    updated = []
    for flat, row in plan.changes:
        changed = False
        for name, value in (("floor", row.floor), ("area_sqft", row.area_sqft)):
            if value is not None and getattr(flat, name) != value:
                setattr(flat, name, value)
                changed = True
        if changed:
            updated.append(str(flat.id))
    return updated


async def confirm_import(db: AsyncSession, access: Access, file: UploadFile) -> ImportResult:
    sheet = await _read(db, access.society.id, file)
    if sheet.problems:
        raise Unprocessable(
            "import_has_problems",
            "Fix the problems in the sheet first",
            {"problems": len(sheet.problems)},
        )
    society_id = access.society.id
    # Two imports of one society take turns.
    await db.execute(select(Society.id).where(Society.id == society_id).with_for_update())
    plan = await _plan(db, society_id, sheet.rows)
    conflict = ("import_conflict", "Something changed while importing. Try again")
    db.add_all(plan.blocks)
    await flush_unique(db, *conflict)
    db.add_all(plan.flats)
    updated = _update_flats(plan)
    await flush_unique(db, *conflict)

    users = await find_or_add_many(db, {person.phone: person.name for person in plan.people})
    today = society_today(access.society)
    flat_users = [
        FlatUser(
            id=uuid4(),
            society_id=society_id,
            flat_id=person.flat_id,
            user_id=users[person.phone],
            relation=person.relation,
            lives_here=person.lives_here,
            approves_visitors=person.lives_here,
            sees_bills=True,
            pays_bills=True,
            added_by_user_id=access.user.id,
            starts_on=today,
        )
        for person in plan.people
    ]
    db.add_all(flat_users)
    await flush_unique(db, *conflict)
    audit(
        db,
        access,
        "import.confirmed",
        "society",
        society_id,
        block_ids=[str(block.id) for block in plan.blocks],
        flat_ids=[str(flat.id) for flat in plan.flats],
        updated_flat_ids=updated,
        flat_user_ids=[str(flat_user.id) for flat_user in flat_users],
    )
    return ImportResult(
        blocks_created=len(plan.blocks),
        flats_created=len(plan.flats),
        people_added=len(flat_users),
    )
