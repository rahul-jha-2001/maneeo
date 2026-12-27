"""Maids, drivers and others who come every day."""

from collections.abc import Awaitable, Callable, Collection, Sequence
from uuid import UUID, uuid4

from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate.common import flat_labels, new_code, require_flats
from src.gate.models import DailyHelp, DailyHelpFlat, GateVisit
from src.gate.schemas import DailyHelpIn, DailyHelpOut, DailyHelpPatch, GateHelp
from src.gate.views import photo_links
from src.identity.phone import normalize_in_phone
from src.properties.access import Access
from src.shared.audit import record_audit
from src.shared.errors import Conflict, NotFound

CODE_TRIES = 20


async def flats_of(
    db: AsyncSession, society_id: UUID, helper_ids: Collection[UUID]
) -> dict[UUID, set[UUID]]:
    rows = await db.execute(
        select(DailyHelpFlat.daily_help_id, DailyHelpFlat.flat_id).where(
            DailyHelpFlat.society_id == society_id,
            DailyHelpFlat.daily_help_id.in_(helper_ids),
        )
    )
    result: dict[UUID, set[UUID]] = {helper_id: set() for helper_id in helper_ids}
    for helper_id, flat_id in rows:
        result[helper_id].add(flat_id)
    return result


async def _outs(
    db: AsyncSession, access: Access, helpers: Sequence[DailyHelp]
) -> list[DailyHelpOut]:
    society_id = access.society.id
    ids = [h.id for h in helpers]
    works = await flats_of(db, society_id, ids)
    if not access.is_office:
        works = {helper_id: flats & access.flat_ids for helper_id, flats in works.items()}
    labels = await flat_labels(db, society_id, set().union(*works.values()))
    entries = await db.execute(
        select(GateVisit.daily_help_id, GateVisit.entered_at)
        .where(
            GateVisit.society_id == society_id,
            GateVisit.status == "inside",
            GateVisit.daily_help_id.in_(ids),
        )
        .order_by(GateVisit.entered_at)
    )
    inside = {row.daily_help_id: row.entered_at for row in entries}
    photos = await photo_links(db, society_id, [h.photo_file_id for h in helpers])
    return [
        DailyHelpOut(
            id=h.id,
            name=h.name,
            work_type=h.work_type,
            code=h.code if access.is_office else None,
            phone=h.phone if access.is_office else None,
            is_active=h.is_active,
            flat_labels=[label for flat_id, label in labels.items() if flat_id in works[h.id]],
            photo=photos.get(h.photo_file_id) if h.photo_file_id else None,
            inside_since=inside.get(h.id),
        )
        for h in helpers
    ]


async def list_for(db: AsyncSession, access: Access) -> list[DailyHelpOut]:
    query = select(DailyHelp).where(DailyHelp.society_id == access.society.id)
    if not access.is_office:
        query = query.where(
            DailyHelp.is_active,
            DailyHelp.id.in_(
                select(DailyHelpFlat.daily_help_id).where(
                    DailyHelpFlat.flat_id.in_(access.flat_ids)
                )
            ),
        )
    helpers = (await db.scalars(query.order_by(DailyHelp.name, DailyHelp.id))).all()
    return await _outs(db, access, helpers)


async def _save_with_code(
    db: AsyncSession, code: str | None, save: Callable[[str | None], Awaitable[DailyHelp]]
) -> DailyHelp:
    """Run ``save`` in a savepoint, with another code while the one used is taken.

    ``None`` keeps the code the row has. ``save`` must make all its changes itself: anything
    pending from before would be written outside the savepoint.
    """
    for _ in range(CODE_TRIES):
        try:
            async with db.begin_nested():
                helper = await save(code)
            return helper
        except IntegrityError:
            code = new_code(4)
    raise Conflict("no_free_code", "Could not make a code. Try again")


def _audit(
    db: AsyncSession, access: Access, action: str, helper_id: UUID, fields: list[str]
) -> None:
    record_audit(
        db,
        action=action,
        entity_type="daily_help",
        entity_id=helper_id,
        actor_user_id=access.user.id,
        society_id=access.society.id,
        details={"fields": sorted(fields)},
    )


def _set_flats(db: AsyncSession, society_id: UUID, helper_id: UUID, flat_ids: set[UUID]) -> None:
    db.add_all(
        DailyHelpFlat(society_id=society_id, daily_help_id=helper_id, flat_id=flat_id)
        for flat_id in flat_ids
    )


async def _check_photo(db: AsyncSession, access: Access, photo_id: UUID | None) -> None:
    if photo_id is not None:
        await files.require_files(
            db,
            society_id=access.society.id,
            file_ids=[photo_id],
            purpose="daily_help",
            user_id=access.user.id,
        )


async def create(db: AsyncSession, access: Access, body: DailyHelpIn) -> DailyHelpOut:
    society_id = access.society.id
    await require_flats(db, society_id, body.flat_ids)
    await _check_photo(db, access, body.photo_id)
    phone = normalize_in_phone(body.phone) if body.phone else None

    async def save(code: str | None) -> DailyHelp:
        assert code is not None
        helper = DailyHelp(
            id=uuid4(),
            society_id=society_id,
            name=body.name,
            phone=phone,
            work_type=body.work_type,
            code=code,
            is_active=True,
            photo_file_id=body.photo_id,
        )
        db.add(helper)
        return helper

    helper = await _save_with_code(db, new_code(4), save)
    _set_flats(db, society_id, helper.id, set(body.flat_ids))
    _audit(db, access, "gate.daily_help_create", helper.id, list(body.model_fields_set))
    await db.commit()
    return (await _outs(db, access, [helper]))[0]


async def update_one(
    db: AsyncSession, access: Access, helper_id: UUID, body: DailyHelpPatch
) -> DailyHelpOut:
    society_id = access.society.id
    sent = body.model_fields_set
    phone = normalize_in_phone(body.phone) if body.phone else None
    if body.flat_ids is not None:
        await require_flats(db, society_id, body.flat_ids)
    await _check_photo(db, access, body.photo_id)

    async def save(code: str | None) -> DailyHelp:
        helper = await db.scalar(
            select(DailyHelp)
            .where(DailyHelp.society_id == society_id, DailyHelp.id == helper_id)
            .with_for_update()
            .execution_options(populate_existing=True)
        )
        if helper is None:
            raise NotFound("daily_help_not_found", "Daily help not found")
        if body.name is not None:
            helper.name = body.name
        if body.work_type is not None:
            helper.work_type = body.work_type
        if "phone" in sent:
            helper.phone = phone
        if "photo_id" in sent and body.photo_id != helper.photo_file_id:
            old, helper.photo_file_id = helper.photo_file_id, body.photo_id
            if old is not None:
                await files.delete_files(db, society_id=society_id, file_ids=[old])
        if body.is_active is not None:
            helper.is_active = body.is_active
        if code is not None:
            helper.code = code
        return helper

    # Turning someone back on may find their old code taken.
    helper = await _save_with_code(db, None, save)
    if body.flat_ids is not None:
        await db.execute(delete(DailyHelpFlat).where(DailyHelpFlat.daily_help_id == helper.id))
        _set_flats(db, society_id, helper.id, set(body.flat_ids))
        await db.flush()
    _audit(db, access, "gate.daily_help_update", helper.id, list(sent))
    await db.commit()
    return (await _outs(db, access, [helper]))[0]


async def for_gate(db: AsyncSession, society_id: UUID) -> list[GateHelp]:
    helpers = (
        await db.scalars(
            select(DailyHelp)
            .where(DailyHelp.society_id == society_id, DailyHelp.is_active)
            .order_by(DailyHelp.name, DailyHelp.id)
        )
    ).all()
    works = await flats_of(db, society_id, [h.id for h in helpers])
    photos = await photo_links(db, society_id, [h.photo_file_id for h in helpers])
    return [
        GateHelp(
            id=h.id,
            code=h.code,
            name=h.name,
            work_type=h.work_type,
            flat_ids=sorted(works[h.id]),
            photo=photos.get(h.photo_file_id) if h.photo_file_id else None,
        )
        for h in helpers
    ]
