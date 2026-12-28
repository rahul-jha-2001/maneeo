"""Saves what a gate phone sends, exactly once and with the server's own time.

The phone records nothing by itself: a step counts only when it is saved here."""

from datetime import datetime
from typing import Literal
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.exc import DataError, IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate import messages
from src.gate.common import flat_labels, user_names, vehicle_number
from src.gate.daily_help import works_in
from src.gate.dependencies import GatePhone
from src.gate.devices import lock_device
from src.gate.models import GateCode, GateEvent, GateVisit, GateVisitFlat, GuardShift
from src.gate.passes import is_usable, lock_pass, use_entry
from src.gate.schemas import GateEventIn, NewVisit, SyncIn, SyncOut, SyncResult
from src.gate.visits import lock_visit, may_phone, next_status, visit_flats
from src.identity.phone import normalize_in_phone
from src.properties.access import flat_user_ids
from src.properties.models import Flat, Society
from src.shared.audit import record_audit
from src.shared.errors import Unprocessable
from src.shared.models import AuditEvent, utc_now

REJECTED = "gate.event_rejected"


class Rejected(Exception):
    def __init__(self, code: str) -> None:
        super().__init__(code)
        self.code = code


async def sync(db: AsyncSession, phone: GatePhone, body: SyncIn) -> SyncOut:
    society, device_id, gate_id = phone.society, phone.device.id, phone.device.gate_id
    society_id = society.id
    # One upload at a time per phone, so a batch sent twice at once is saved once.
    await lock_device(db, device_id)
    phone.device.last_seen_at = utc_now()
    await db.flush()

    results = []
    for event in body.events:
        try:
            async with db.begin_nested():
                status = await _save(db, society, device_id, gate_id, event)
            results.append(SyncResult(id=event.id, status=status))
            continue
        except Rejected as rejected:
            code = rejected.code
        except (IntegrityError, DataError):
            # An id that belongs to someone else, or text the database cannot hold.
            code = "not_allowed_now"
        await _keep_rejected(db, society_id, device_id, event, code)
        results.append(SyncResult(id=event.id, status="rejected", code=code))
    await db.commit()
    return SyncOut(results=results)


async def _keep_rejected(
    db: AsyncSession, society_id: UUID, device_id: UUID, event: GateEventIn, code: str
) -> None:
    """The register refuses it, but the audit log says what the phone sent. Sending it again
    adds nothing."""
    kept = await db.scalar(
        select(AuditEvent.id)
        .where(
            AuditEvent.society_id == society_id,
            AuditEvent.action == REJECTED,
            AuditEvent.entity_id == event.id,
            AuditEvent.details["device_id"].astext == str(device_id),
        )
        .limit(1)
    )
    if kept is not None:
        return
    record_audit(
        db,
        action=REJECTED,
        entity_type="gate_event",
        entity_id=event.id,
        actor_user_id=None,
        society_id=society_id,
        details={
            "code": code,
            "kind": event.kind,
            "visit_id": str(event.visit_id),
            "shift_id": str(event.shift_id),
            "device_id": str(device_id),
        },
    )
    await db.flush()


async def _save(
    db: AsyncSession, society: Society, device_id: UUID, gate_id: UUID, event: GateEventIn
) -> Literal["saved", "already_saved"]:
    society_id = society.id
    saved_by = (
        await db.execute(select(GateEvent.gate_device_id).where(GateEvent.id == event.id))
    ).first()
    if saved_by is not None:
        if saved_by[0] == device_id:
            return "already_saved"
        raise Rejected("not_allowed_now")
    shift = await db.scalar(
        select(GuardShift).where(
            GuardShift.id == event.shift_id, GuardShift.gate_device_id == device_id
        )
    )
    if shift is None:
        raise Rejected("unknown_shift")
    if shift.ended_at is not None:
        raise Rejected("no_open_shift")

    record = GateEvent(
        id=event.id,
        society_id=society_id,
        visit_id=event.visit_id,
        kind=event.kind,
        guard_shift_id=shift.id,
        gate_device_id=device_id,
        occurred_at=utc_now(),
    )
    if event.kind == "arrived":
        if event.visit is None:
            raise Rejected("missing_field")
        await _arrive(db, society_id, gate_id, event.visit, record)
    else:
        record.flat_id = await _change(db, society, event, record.occurred_at)
        db.add(record)
    return "saved"


async def _change(
    db: AsyncSession, society: Society, event: GateEventIn, now: datetime
) -> UUID | None:
    """Apply an answer, entry or exit. Returns the flat an answer is about."""
    society_id = society.id
    answer = event.kind in ("approved", "refused", "no_response")
    by_phone = event.kind in ("approved", "refused")
    if (answer and event.flat_id is None) or (by_phone and event.decided_via is None):
        raise Rejected("missing_field")
    visit = await lock_visit(db, society_id, event.visit_id)
    if visit is None:
        raise Rejected("unknown_visit")

    if event.kind == "entered":
        if visit.status != "approved":
            raise Rejected("not_allowed_now")
        visit.status, visit.entered_at = "inside", now
        return None
    if event.kind == "left":
        if visit.status != "inside":
            raise Rejected("not_allowed_now")
        visit.status, visit.left_at = "left", now
        return None

    assert event.flat_id is not None
    rows = await visit_flats(db, visit.id)
    row = rows.get(event.flat_id)
    if row is None:
        raise Rejected("unknown_flat")
    open_to = ("pending", "no_response") if by_phone else ("pending",)
    if row.decision not in open_to or visit.status == "left":
        raise Rejected("not_allowed_now")
    if not await may_phone(db, society, visit, row.flat_id):
        raise Rejected("ask_app_first")
    row.decision = event.kind
    if by_phone:
        row.decided_via, row.decided_at = "phone_call", now
    visit.status = next_status(visit.status, [r.decision for r in rows.values()])
    if by_phone:
        labels = await flat_labels(db, society_id, [row.flat_id])
        await messages.was_this_your_visitor(
            db,
            society_id,
            visit.id,
            await flat_user_ids(db, society_id, [row.flat_id]),
            labels[row.flat_id],
        )
    return row.flat_id


def _phone_as_typed(raw: str | None) -> str | None:
    """A badly typed number must not lose the entry."""
    if raw is None:
        return None
    try:
        return normalize_in_phone(raw)
    except Unprocessable:
        return raw


async def _arrive(
    db: AsyncSession,
    society_id: UUID,
    gate_id: UUID,
    new: NewVisit,
    record: GateEvent,
) -> None:
    flat_ids = list(dict.fromkeys(new.flat_ids))
    known = set(
        await db.scalars(
            select(Flat.id).where(Flat.society_id == society_id, Flat.id.in_(flat_ids))
        )
    )
    if set(flat_ids) - known:
        raise Rejected("unknown_flat")
    if await lock_visit(db, society_id, record.visit_id) is not None:
        raise Rejected("not_allowed_now")

    approved: dict[UUID, str] = {}  # flat -> "pass" or "daily_help"
    helper: GateCode | None = None
    if new.gate_code_id is not None:
        helper = await db.scalar(
            select(GateCode).where(
                GateCode.society_id == society_id, GateCode.id == new.gate_code_id
            )
        )
        if helper is None or not helper.is_active:
            raise Rejected("unknown_daily_help")
        works = (await works_in(db, society_id, [helper.user_id]))[helper.user_id]
        for flat_id in works.keys() & set(flat_ids):
            approved[flat_id] = "daily_help"
    if new.pass_id is not None:
        found = await lock_pass(db, society_id, new.pass_id)
        if found is None or found[0].flat_id not in flat_ids:
            raise Rejected("invalid_pass")
        guest_pass, maker_allowed = found
        if not maker_allowed or not is_usable(guest_pass, record.occurred_at):
            raise Rejected("invalid_pass")
        use_entry(guest_pass)
        approved[guest_pass.flat_id] = "pass"

    visit = GateVisit(
        id=record.visit_id,
        society_id=society_id,
        gate_id=gate_id,
        kind=new.kind,
        visitor_name=new.visitor_name,
        visitor_phone=_phone_as_typed(new.visitor_phone),
        vehicle_number=vehicle_number(new.vehicle_number),
        company=new.company,
        party_size=new.party_size,
        pass_id=new.pass_id,
        gate_code_id=new.gate_code_id,
        status="approved" if approved else "waiting",
        arrived_at=record.occurred_at,
    )
    db.add(visit)
    await db.flush()
    db.add(record)
    for flat_id in flat_ids:
        via = approved.get(flat_id)
        db.add(
            GateVisitFlat(
                society_id=society_id,
                visit_id=visit.id,
                flat_id=flat_id,
                decision="approved" if via else "pending",
                decided_via=via,
                decided_at=record.occurred_at if via else None,
            )
        )
        if via:
            db.add(
                GateEvent(
                    society_id=society_id,
                    visit_id=visit.id,
                    kind="approved",
                    flat_id=flat_id,
                    occurred_at=record.occurred_at,
                )
            )
    await db.flush()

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
                new.kind,
                names[helper.user_id] if helper and approved[flat_id] == "daily_help" else None,
            )
        else:
            await messages.visitor_waiting(
                db, society_id, visit.id, flat_id, labels[flat_id], new.kind
            )
