"""Maids, drivers and others who come every day. Each is a user with one gate code in the
society, and one ``flat_users`` row for every flat they work in."""

from collections import Counter, defaultdict
from collections.abc import Awaitable, Callable, Collection, Sequence
from uuid import UUID, uuid4

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate.common import flat_labels, new_code, require_flats, user_names
from src.gate.models import GateCode, GateVisit
from src.gate.schemas import DailyHelpIn, DailyHelpOut, DailyHelpPatch, FlatRef, GateHelp
from src.gate.views import photo_links
from src.identity.models import User
from src.properties.access import Access
from src.properties.common import audit, flush_unique, society_today
from src.properties.models import HELP, FlatUser
from src.properties.people import find_or_add
from src.shared.errors import Conflict, NotFound

CODE_TRIES = 20


async def works_in(
    db: AsyncSession, society_id: UUID, user_ids: Collection[UUID]
) -> defaultdict[UUID, dict[UUID, str]]:
    """Person -> the flats they work in now, and as what."""
    result: defaultdict[UUID, dict[UUID, str]] = defaultdict(dict)
    for user_id, flat_id, relation in await db.execute(
        select(FlatUser.user_id, FlatUser.flat_id, FlatUser.relation).where(
            FlatUser.society_id == society_id,
            FlatUser.user_id.in_(user_ids),
            FlatUser.status == "active",
            FlatUser.relation.in_(HELP),
        )
    ):
        result[user_id][flat_id] = relation
    return result


async def _outs(db: AsyncSession, access: Access, codes: Sequence[GateCode]) -> list[DailyHelpOut]:
    society_id = access.society.id
    office = access.can("people")
    people = {
        user.id: user
        for user in await db.scalars(select(User).where(User.id.in_([c.user_id for c in codes])))
    }
    works = await works_in(db, society_id, people)
    if not office:
        for user_id, flats in works.items():
            works[user_id] = {i: r for i, r in flats.items() if i in access.flat_ids}
    labels = await flat_labels(db, society_id, {i for flats in works.values() for i in flats})
    entries = await db.execute(
        select(GateVisit.gate_code_id, GateVisit.entered_at)
        .where(
            GateVisit.society_id == society_id,
            GateVisit.status == "inside",
            GateVisit.gate_code_id.in_([c.id for c in codes]),
        )
        .order_by(GateVisit.entered_at)
    )
    inside = {row.gate_code_id: row.entered_at for row in entries}
    photos = await photo_links(db, society_id, [c.photo_file_id for c in codes])
    outs = [
        DailyHelpOut.model_validate(
            {
                "id": code.id,
                "user_id": code.user_id,
                "name": people[code.user_id].display_name,
                "relations": sorted(set(works[code.user_id].values())),
                "code": code.code if office else None,
                "phone": people[code.user_id].phone if office else None,
                "is_active": code.is_active,
                "flats": [
                    FlatRef(id=flat_id, label=label)
                    for flat_id, label in labels.items()
                    if flat_id in works[code.user_id]
                ],
                "photo": photos.get(code.photo_file_id) if code.photo_file_id else None,
                "inside_since": inside.get(code.id),
            }
        )
        for code in codes
    ]
    return sorted(outs, key=lambda out: (out.name, out.id))


async def list_for(db: AsyncSession, access: Access) -> list[DailyHelpOut]:
    query = select(GateCode).where(GateCode.society_id == access.society.id)
    if not access.can("people"):
        query = query.where(
            GateCode.is_active,
            GateCode.user_id.in_(
                select(FlatUser.user_id).where(
                    FlatUser.flat_id.in_(access.flat_ids),
                    FlatUser.status == "active",
                    FlatUser.relation.in_(HELP),
                )
            ),
        )
    return await _outs(db, access, (await db.scalars(query)).all())


async def _save_with_code(
    db: AsyncSession, code: str | None, save: Callable[[str | None], Awaitable[GateCode]]
) -> GateCode:
    """Run ``save`` in a savepoint, with another code while the one used is taken.

    ``None`` keeps the code the row has. ``save`` must make all its changes itself: anything
    pending from before would be written outside the savepoint.
    """
    for _ in range(CODE_TRIES):
        try:
            async with db.begin_nested():
                saved = await save(code)
            return saved
        except IntegrityError:
            code = new_code(4)
    raise Conflict("no_free_code", "Could not make a code. Try again")


async def _set_flats(
    db: AsyncSession,
    access: Access,
    user_id: UUID,
    flat_ids: set[UUID] | None,
    relation: str | None,
) -> None:
    """``None`` keeps what there is. Work that stops is ended, not deleted."""
    today = society_today(access.society)
    links = {
        link.flat_id: link
        for link in await db.scalars(
            select(FlatUser)
            .where(
                FlatUser.society_id == access.society.id,
                FlatUser.user_id == user_id,
                FlatUser.status == "active",
                FlatUser.relation.in_(HELP),
            )
            .with_for_update()
        )
    }
    usual = Counter(link.relation for link in links.values()).most_common(1)
    for flat_id, link in links.items():
        if flat_ids is not None and flat_id not in flat_ids:
            link.status, link.ends_on = "ended", max(today, link.starts_on)
        elif relation is not None:
            link.relation = relation
    db.add_all(
        FlatUser(
            society_id=access.society.id,
            flat_id=flat_id,
            user_id=user_id,
            relation=relation or (usual[0][0] if usual else "helper"),
            lives_here=False,
            approves_visitors=False,
            sees_bills=False,
            pays_bills=False,
            added_by_user_id=access.user.id,
            starts_on=today,
        )
        for flat_id in (flat_ids or set()) - links.keys()
    )
    await flush_unique(db, "already_added", "This person is already on this flat")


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
    user_id = (await find_or_add(db, body.name, body.phone)).id
    known = await db.scalar(
        select(GateCode.id).where(GateCode.society_id == society_id, GateCode.user_id == user_id)
    )
    if known is not None:
        raise Conflict("already_added", "This person already has a gate code")

    async def save(code: str | None) -> GateCode:
        assert code is not None
        gate_code = GateCode(
            id=uuid4(),
            society_id=society_id,
            user_id=user_id,
            code=code,
            is_active=True,
            photo_file_id=body.photo_id,
        )
        db.add(gate_code)
        return gate_code

    gate_code = await _save_with_code(db, new_code(4), save)
    await _set_flats(db, access, user_id, set(body.flat_ids), body.relation)
    fields = sorted(body.model_fields_set)
    audit(db, access, "gate.daily_help_create", "gate_code", gate_code.id, fields=fields)
    await db.commit()
    return (await _outs(db, access, [gate_code]))[0]


async def update_one(
    db: AsyncSession, access: Access, gate_code_id: UUID, body: DailyHelpPatch
) -> DailyHelpOut:
    society_id = access.society.id
    sent = body.model_fields_set
    if body.flat_ids is not None:
        await require_flats(db, society_id, body.flat_ids)
    await _check_photo(db, access, body.photo_id)

    async def save(code: str | None) -> GateCode:
        gate_code = await db.scalar(
            select(GateCode)
            .where(GateCode.society_id == society_id, GateCode.id == gate_code_id)
            .with_for_update()
            .execution_options(populate_existing=True)
        )
        if gate_code is None:
            raise NotFound("daily_help_not_found", "Daily help not found")
        if "photo_id" in sent and body.photo_id != gate_code.photo_file_id:
            old, gate_code.photo_file_id = gate_code.photo_file_id, body.photo_id
            if old is not None:
                await files.delete_files(db, society_id=society_id, file_ids=[old])
        if body.is_active is not None:
            gate_code.is_active = body.is_active
        if code is not None:
            gate_code.code = code
        return gate_code

    # Turning someone back on may find their old code taken.
    gate_code = await _save_with_code(db, None, save)
    flat_ids = set(body.flat_ids) if body.flat_ids is not None else None
    await _set_flats(db, access, gate_code.user_id, flat_ids, body.relation)
    audit(db, access, "gate.daily_help_update", "gate_code", gate_code.id, fields=sorted(sent))
    await db.commit()
    return (await _outs(db, access, [gate_code]))[0]


async def for_gate(db: AsyncSession, society_id: UUID) -> list[GateHelp]:
    codes = (
        await db.scalars(
            select(GateCode).where(GateCode.society_id == society_id, GateCode.is_active)
        )
    ).all()
    works = await works_in(db, society_id, [c.user_id for c in codes])
    names = await user_names(db, [c.user_id for c in codes])
    photos = await photo_links(db, society_id, [c.photo_file_id for c in codes])
    outs = [
        GateHelp.model_validate(
            {
                "id": code.id,
                "code": code.code,
                "name": names[code.user_id],
                "relations": sorted(set(works[code.user_id].values())),
                "flat_ids": sorted(works[code.user_id]),
                "photo": photos.get(code.photo_file_id) if code.photo_file_id else None,
            }
        )
        for code in codes
    ]
    return sorted(outs, key=lambda out: (out.name, out.id))
