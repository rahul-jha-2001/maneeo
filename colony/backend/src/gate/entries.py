"""Recording arrivals and moving a visit through the gate."""

from uuid import UUID, uuid4

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate import messages
from src.gate.common import (
    flat_labels,
    is_expired,
    lock_visit,
    may_phone,
    next_status,
    require_flats,
    user_names,
    vehicle_number,
    visit_flats,
)
from src.gate.daily_help import works_in
from src.gate.models import GateCode, GateEvent, GateVisit, GateVisitFlat, GuardShift
from src.gate.passes import is_usable, lock_pass, use_entry
from src.gate.schemas import NewVisit, PhoneAnswerIn, VisitOut
from src.gate.views import visit_outs
from src.identity.phone import normalize_in_phone
from src.properties.access import Access, flat_user_ids
from src.shared.errors import Conflict, NotFound, Unprocessable
from src.shared.models import utc_now


def _phone_as_typed(raw: str | None) -> str | None:
    """A badly typed number must not lose the entry."""
    if raw is None:
        return None
    try:
        return normalize_in_phone(raw)
    except Unprocessable:
        return raw


async def _saved_visit(db: AsyncSession, access: Access, visit_id: UUID) -> VisitOut | None:
    existing = await db.get(GateVisit, visit_id, populate_existing=True)
    if existing is None:
        return None
    arrived_by = await db.scalar(
        select(GuardShift.user_id)
        .join(GateEvent, GateEvent.guard_shift_id == GuardShift.id)
        .where(GateEvent.visit_id == existing.id, GateEvent.kind == "arrived")
    )
    if existing.society_id != access.society.id or arrived_by != access.user.id:
        raise Conflict("id_taken", "This visit id is already used")
    return (await visit_outs(db, access.society, [existing]))[0]


async def arrive(db: AsyncSession, access: Access, shift: GuardShift, body: NewVisit) -> VisitOut:
    if saved := await _saved_visit(db, access, body.id):
        return saved
    society_id = access.society.id
    flat_ids = list(dict.fromkeys(body.flat_ids))
    await require_flats(db, society_id, flat_ids)

    if body.photo_id is None and body.gate_code_id is None:
        raise Unprocessable("photo_required", "Take a photo of the visitor")
    if body.photo_id is not None:
        await files.require_files(
            db,
            society_id=society_id,
            file_ids=[body.photo_id],
            purpose="visitor",
            user_id=access.user.id,
        )
        used = await db.scalar(
            select(GateVisit.id).where(GateVisit.photo_file_id == body.photo_id).limit(1)
        )
        if used is not None:
            if used == body.id and (saved := await _saved_visit(db, access, body.id)):
                return saved
            raise Unprocessable("invalid_file", "A photo cannot be used here")

    approved: dict[UUID, str] = {}
    helper: GateCode | None = None
    if body.gate_code_id is not None:
        helper = await db.scalar(
            select(GateCode).where(
                GateCode.society_id == society_id, GateCode.id == body.gate_code_id
            )
        )
        if helper is None or not helper.is_active:
            raise Conflict("unknown_daily_help", "This daily help code does not work")
        works = (await works_in(db, society_id, [helper.user_id]))[helper.user_id]
        for flat_id in works.keys() & set(flat_ids):
            approved[flat_id] = "daily_help"

    now = utc_now()
    try:
        async with db.begin_nested():
            if body.pass_id is not None:
                found = await lock_pass(db, society_id, body.pass_id)
                # The same entry sent twice at once: the other one just used the pass.
                if saved := await _saved_visit(db, access, body.id):
                    return saved
                if found is None or found[0].flat_id not in flat_ids:
                    raise Conflict("invalid_pass", "This pass cannot be used")
                guest_pass, maker_allowed = found
                if not maker_allowed or not is_usable(guest_pass, now):
                    raise Conflict("invalid_pass", "This pass cannot be used")
                use_entry(guest_pass)
                approved[guest_pass.flat_id] = "pass"

            visit = GateVisit(
                id=body.id,
                society_id=society_id,
                gate_id=shift.gate_id,
                kind=body.kind,
                visitor_name=body.visitor_name,
                visitor_phone=_phone_as_typed(body.visitor_phone),
                vehicle_number=vehicle_number(body.vehicle_number),
                company=body.company,
                party_size=body.party_size,
                photo_file_id=body.photo_id,
                pass_id=body.pass_id,
                gate_code_id=body.gate_code_id,
                status="approved" if approved else "waiting",
                arrived_at=now,
                asked_at=now,
            )
            db.add(visit)
            await db.flush()
            db.add(
                GateEvent(
                    id=uuid4(),
                    society_id=society_id,
                    visit_id=visit.id,
                    kind="arrived",
                    guard_shift_id=shift.id,
                    actor_user_id=access.user.id,
                    occurred_at=now,
                )
            )
            for flat_id in flat_ids:
                via = approved.get(flat_id)
                db.add(
                    GateVisitFlat(
                        society_id=society_id,
                        visit_id=visit.id,
                        flat_id=flat_id,
                        decision="approved" if via else "pending",
                        decided_via=via,
                        decided_at=now if via else None,
                    )
                )
                if via:
                    db.add(
                        GateEvent(
                            society_id=society_id,
                            visit_id=visit.id,
                            kind="approved",
                            flat_id=flat_id,
                            occurred_at=now,
                        )
                    )
            await db.flush()
    except IntegrityError as error:
        if saved := await _saved_visit(db, access, body.id):
            return saved
        raise Unprocessable("invalid_file", "A photo cannot be used here") from error

    labels = await flat_labels(db, society_id, flat_ids)
    names = await user_names(db, [helper.user_id]) if helper else {}
    for flat_id in flat_ids:
        if flat_id in approved:
            await messages.visitor_arrived(
                db,
                society_id,
                visit.id,
                flat_id,
                labels[flat_id],
                body.kind,
                names[helper.user_id] if helper and approved[flat_id] == "daily_help" else None,
            )
        else:
            await messages.visitor_waiting(
                db, society_id, visit.id, flat_id, labels[flat_id], body.kind
            )
    await db.commit()
    return (await visit_outs(db, access.society, [visit]))[0]


async def ask_again(
    db: AsyncSession, access: Access, shift: GuardShift, visit_id: UUID
) -> VisitOut:
    society_id = access.society.id
    visit = await lock_visit(db, society_id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.status != "waiting":
        raise Conflict("not_allowed_now", "Can only ask again while waiting for an answer")
    now = utc_now()
    if is_expired(visit, now):
        rows = await visit_flats(db, visit.id)
        unanswered = [r for r in rows.values() if r.decision in ("pending", "no_response")]
        visit.asked_at = now
        for row in unanswered:
            row.decision = "pending"
        db.add(
            GateEvent(
                society_id=society_id,
                visit_id=visit.id,
                kind="asked_again",
                guard_shift_id=shift.id,
                actor_user_id=access.user.id,
                occurred_at=now,
            )
        )
        flat_ids = [r.flat_id for r in unanswered]
        labels = await flat_labels(db, society_id, flat_ids)
        for flat_id in flat_ids:
            await messages.visitor_waiting(
                db, society_id, visit.id, flat_id, labels[flat_id], visit.kind
            )
        await db.commit()
    return (await visit_outs(db, access.society, [visit]))[0]


async def phone_answer(
    db: AsyncSession, access: Access, shift: GuardShift, visit_id: UUID, body: PhoneAnswerIn
) -> VisitOut:
    society_id = access.society.id
    visit = await lock_visit(db, society_id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    rows = await visit_flats(db, visit.id)
    row = rows.get(body.flat_id)
    if row is None:
        raise NotFound("flat_not_found", "Flat not found")
    if row.decision == body.decision and row.decided_via == "phone_call":
        return (await visit_outs(db, access.society, [visit]))[0]
    if row.decision not in ("pending", "no_response") or visit.status in (
        "inside",
        "left",
        "turned_away",
    ):
        raise Conflict("not_allowed_now", "This visit cannot take a phone answer now")
    now = utc_now()
    if not await may_phone(db, access.society, visit, row.flat_id, now):
        raise Conflict("ask_app_first", "Wait for the answer in the app first")

    row.decision = body.decision
    row.decided_via = "phone_call"
    row.decided_at = now
    db.add(
        GateEvent(
            society_id=society_id,
            visit_id=visit.id,
            kind=body.decision,
            flat_id=row.flat_id,
            guard_shift_id=shift.id,
            actor_user_id=access.user.id,
            occurred_at=now,
        )
    )
    visit.status = next_status(visit.status, [r.decision for r in rows.values()])
    labels = await flat_labels(db, society_id, [row.flat_id])
    await messages.was_this_your_visitor(
        db,
        society_id,
        visit.id,
        await flat_user_ids(db, society_id, [row.flat_id]),
        labels[row.flat_id],
    )
    await db.commit()
    return (await visit_outs(db, access.society, [visit]))[0]


async def enter(db: AsyncSession, access: Access, shift: GuardShift, visit_id: UUID) -> VisitOut:
    visit = await lock_visit(db, access.society.id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.status == "inside":
        return (await visit_outs(db, access.society, [visit]))[0]
    if visit.status != "approved":
        raise Conflict("not_allowed_now", "This visitor is not approved to enter")
    now = utc_now()
    visit.status, visit.entered_at = "inside", now
    db.add(
        GateEvent(
            society_id=access.society.id,
            visit_id=visit.id,
            kind="entered",
            guard_shift_id=shift.id,
            actor_user_id=access.user.id,
            occurred_at=now,
        )
    )
    await db.commit()
    return (await visit_outs(db, access.society, [visit]))[0]


async def leave(db: AsyncSession, access: Access, shift: GuardShift, visit_id: UUID) -> VisitOut:
    visit = await lock_visit(db, access.society.id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.status == "left":
        return (await visit_outs(db, access.society, [visit]))[0]
    if visit.status != "inside":
        raise Conflict("not_allowed_now", "This visitor is not inside")
    now = utc_now()
    visit.status, visit.left_at = "left", now
    db.add(
        GateEvent(
            society_id=access.society.id,
            visit_id=visit.id,
            kind="left",
            guard_shift_id=shift.id,
            actor_user_id=access.user.id,
            occurred_at=now,
        )
    )
    await db.commit()
    return (await visit_outs(db, access.society, [visit]))[0]


async def turn_away(
    db: AsyncSession, access: Access, shift: GuardShift, visit_id: UUID
) -> VisitOut:
    visit = await lock_visit(db, access.society.id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.status == "turned_away":
        return (await visit_outs(db, access.society, [visit]))[0]
    if visit.status not in ("waiting", "approved"):
        raise Conflict("not_allowed_now", "This visitor cannot be turned away now")
    now = utc_now()
    visit.status = "turned_away"
    db.add(
        GateEvent(
            society_id=access.society.id,
            visit_id=visit.id,
            kind="turned_away",
            guard_shift_id=shift.id,
            actor_user_id=access.user.id,
            occurred_at=now,
        )
    )
    await db.commit()
    return (await visit_outs(db, access.society, [visit]))[0]
