"""The office's register: flags, filters, corrections and gaps."""

from collections.abc import Sequence
from datetime import UTC, datetime, timedelta
from typing import Any
from uuid import UUID

from sqlalchemy import ColumnElement, Row, Select, and_, exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import (
    day_start,
    flat_labels,
    guards,
    today,
    user_names,
    vehicle_number,
)
from src.gate.models import (
    GateCorrection,
    GateDevice,
    GateEvent,
    GateVisit,
    GateVisitFlat,
    GuardShift,
)
from src.gate.schemas import (
    CorrectionIn,
    CorrectionOut,
    DeviceGap,
    GateToday,
    RegisterDetail,
    RegisterEvent,
    RegisterRow,
    VisitKind,
)
from src.gate.views import visit_outs
from src.gate.visits import lock_visit
from src.identity.phone import normalize_in_phone
from src.properties.access import Access
from src.properties.models import Society
from src.properties.schemas import PersonRef
from src.shared.audit import record_audit
from src.shared.errors import Conflict, NotFound, Unprocessable
from src.shared.models import utc_now
from src.shared.paging import Cursor
from src.shared.schemas import Page

STILL_INSIDE_AFTER = timedelta(hours=12)
LATE_UPLOAD_AFTER = timedelta(minutes=10)


def flag_columns() -> dict[str, ColumnElement[bool]]:
    """Each flag as SQL, in the order shown, so filtering and paging agree."""
    of_visit = GateEvent.visit_id == GateVisit.id
    flat_of_visit = GateVisitFlat.visit_id == GateVisit.id
    return {
        "recorded_offline": GateVisit.recorded_offline.is_(True),
        "phone_approval": exists().where(
            flat_of_visit,
            GateVisitFlat.decided_via == "phone_call",
            GateVisitFlat.decision == "approved",
        ),
        "pin_not_verified": exists().where(
            of_visit,
            GateEvent.guard_shift_id == GuardShift.id,
            GuardShift.pin_verified.is_(False),
        ),
        "disputed": exists().where(flat_of_visit, GateVisitFlat.resident_check == "disputed"),
        "still_inside": and_(
            GateVisit.status == "inside",
            GateVisit.entered_at < utc_now() - STILL_INSIDE_AFTER,
        ),
        "late_upload": exists().where(
            of_visit,
            GateEvent.gate_device_id.is_not(None),
            GateEvent.received_at > GateEvent.occurred_at + LATE_UPLOAD_AFTER,
        ),
        # See sync: a server-written approval naming a shift is one the server disagreed with,
        # for a guest pass or for daily help no longer allowed in.
        "pass_problem": exists().where(
            of_visit,
            GateEvent.kind == "approved",
            GateEvent.gate_device_id.is_(None),
            GateEvent.guard_shift_id.is_not(None),
        ),
        "corrected": exists().where(GateCorrection.visit_id == GateVisit.id),
    }


def _with_flags(society_id: UUID) -> Select[Any]:
    flags = [column.label(name) for name, column in flag_columns().items()]
    query: Select[Any] = (
        select(GateVisit).add_columns(*flags).where(GateVisit.society_id == society_id)
    )
    return query.execution_options(populate_existing=True)


async def rows_out(db: AsyncSession, society: Society, query: Select[Any]) -> list[RegisterRow]:
    """Run a ``_with_flags`` query and add the guard who recorded each arrival."""
    found: Sequence[Row[Any]] = (await db.execute(query)).all()
    visits: list[GateVisit] = [row[0] for row in found]
    if not visits:
        return []
    recorded_by: dict[UUID, PersonRef] = {}
    # In slices, so a long export stays under the database's parameter limit.
    outs = []
    for start in range(0, len(visits), 5000):
        part = visits[start : start + 5000]
        arrivals = await db.execute(
            select(GateEvent.visit_id, GuardShift.role_id)
            .join(GuardShift, GuardShift.id == GateEvent.guard_shift_id)
            .where(GateEvent.visit_id.in_([v.id for v in part]), GateEvent.kind == "arrived")
        )
        pairs = [(visit_id, role_id) for visit_id, role_id in arrivals]
        people = await guards(db, {role_id for _, role_id in pairs})
        recorded_by |= {visit_id: people[role_id] for visit_id, role_id in pairs}
        outs += await visit_outs(db, society, part)
    flag_names = list(flag_columns())
    return [
        RegisterRow.model_validate(
            out.model_dump()
            | {
                "guard_name": guard.name if guard else None,
                "guard_user_id": guard.id if guard else None,
                "received_at": visit.received_at,
                "details_removed": visit.purged_at is not None,
                "flags": [name for name in flag_names if row._mapping[name]],
            }
        )
        for visit, out, row in zip(visits, outs, found, strict=True)
        for guard in (recorded_by.get(visit.id),)
    ]


async def list_rows(
    db: AsyncSession,
    access: Access,
    *,
    start: datetime | None,
    end: datetime | None,
    before: Cursor | None,
    flat_id: UUID | None,
    kind: VisitKind | None,
    flagged: bool,
    q: str | None,
    limit: int,
) -> Page[RegisterRow]:
    query = _with_flags(access.society.id)
    if start is not None:
        query = query.where(GateVisit.arrived_at >= start)
    if end is not None:
        query = query.where(GateVisit.arrived_at < end)
    if before is not None:
        query = query.where(before.older(GateVisit.arrived_at, GateVisit.id))
    if flat_id is not None:
        query = query.where(
            exists().where(GateVisitFlat.visit_id == GateVisit.id, GateVisitFlat.flat_id == flat_id)
        )
    if kind is not None:
        query = query.where(GateVisit.kind == kind)
    if flagged:
        query = query.where(or_(*flag_columns().values()))
    if q and q.strip():
        text = q.strip()
        matches = [
            GateVisit.visitor_name.icontains(text, autoescape=True),
            GateVisit.company.icontains(text, autoescape=True),
        ]
        if number := vehicle_number(text):
            matches.append(GateVisit.vehicle_number.icontains(number, autoescape=True))
        query = query.where(or_(*matches))
    query = query.order_by(GateVisit.arrived_at.desc(), GateVisit.id.desc())
    rows = await rows_out(db, access.society, query.limit(limit + 1))
    page = rows[:limit]
    more = len(rows) > limit
    return Page(
        items=page, next_before=str(Cursor(page[-1].arrived_at, page[-1].id)) if more else None
    )


async def arrived_between(
    db: AsyncSession, society: Society, start: datetime, end: datetime
) -> list[RegisterRow]:
    query = _with_flags(society.id).where(GateVisit.arrived_at >= start, GateVisit.arrived_at < end)
    return await rows_out(db, society, query.order_by(GateVisit.arrived_at))


async def corrections_of(db: AsyncSession, visit_ids: Sequence[UUID]) -> list[GateCorrection]:
    result: list[GateCorrection] = []
    for start in range(0, len(visit_ids), 5000):
        result += await db.scalars(
            select(GateCorrection)
            .where(GateCorrection.visit_id.in_(visit_ids[start : start + 5000]))
            .order_by(GateCorrection.created_at)
        )
    return result


async def detail(db: AsyncSession, access: Access, visit_id: UUID) -> RegisterDetail:
    society = access.society
    rows = await rows_out(db, society, _with_flags(society.id).where(GateVisit.id == visit_id))
    if not rows:
        raise NotFound("visit_not_found", "Visit not found")
    visit = await db.get_one(GateVisit, visit_id)
    events = (
        await db.scalars(
            select(GateEvent)
            .where(GateEvent.visit_id == visit_id)
            .order_by(GateEvent.occurred_at, GateEvent.received_at, GateEvent.device_seq)
        )
    ).all()
    corrections = await corrections_of(db, [visit_id])
    shift_ids = {
        i
        for i in [*(e.guard_shift_id for e in events), *(c.guard_shift_id for c in corrections)]
        if i
    }
    found = await db.execute(
        select(GuardShift.id, GuardShift.role_id).where(GuardShift.id.in_(shift_ids))
    )
    shifts = {row.id: row.role_id for row in found}
    on_shift = await guards(db, set(shifts.values()))
    users = await user_names(
        db,
        [*(e.actor_user_id for e in events), *(c.corrected_by_user_id for c in corrections)],
    )
    labels = await flat_labels(db, society.id, {e.flat_id for e in events if e.flat_id})

    def by(shift_id: UUID | None, user_id: UUID | None) -> dict[str, object]:
        if shift_id is not None:
            guard = on_shift[shifts[shift_id]]
            return {"by": guard.name, "by_user_id": guard.id}
        name = users.get(user_id) if user_id else None
        return {"by": name or "System", "by_user_id": user_id}

    return RegisterDetail.model_validate(
        rows[0].model_dump()
        | {
            "visitor_phone": visit.visitor_phone,
            "events": [
                RegisterEvent.model_validate(
                    {
                        "kind": e.kind,
                        "flat_label": labels.get(e.flat_id) if e.flat_id else None,
                        **by(e.guard_shift_id, e.actor_user_id),
                        "occurred_at": e.occurred_at,
                        "received_at": e.received_at,
                        "device_seq": e.device_seq,
                    }
                )
                for e in events
            ],
            "corrections": [
                CorrectionOut.model_validate(
                    {
                        "field": c.field,
                        "new_value": c.new_value,
                        "reason": c.reason,
                        **by(c.guard_shift_id, c.corrected_by_user_id),
                        "created_at": c.created_at,
                    }
                )
                for c in corrections
            ],
        }
    )


def _corrected_value(body: CorrectionIn, visit: GateVisit) -> str:
    value = body.new_value
    invalid = Unprocessable("invalid_value", "This value is not valid for that field")
    if body.field == "left_at":
        try:
            left_at = datetime.fromisoformat(value)
        except ValueError:
            raise invalid from None
        if left_at.tzinfo is None or visit.entered_at is None or left_at <= visit.entered_at:
            raise invalid
        return left_at.isoformat()
    if body.field == "party_size":
        if not (value.isascii() and value.isdigit() and 1 <= int(value) <= 50):
            raise invalid
        return str(int(value))
    if body.field == "visitor_phone":
        return normalize_in_phone(value)
    if body.field == "vehicle_number":
        number = vehicle_number(value)
        if number is None:
            raise invalid
        return number
    return value


async def correct(
    db: AsyncSession, access: Access, visit_id: UUID, body: CorrectionIn
) -> RegisterDetail:
    visit = await lock_visit(db, access.society.id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.purged_at is not None:
        raise Conflict("details_removed", "The details of this visit have been removed")
    db.add(
        GateCorrection(
            society_id=access.society.id,
            visit_id=visit.id,
            field=body.field,
            new_value=_corrected_value(body, visit),
            reason=body.reason,
            corrected_by_user_id=access.user.id,
        )
    )
    db.add(
        GateEvent(
            society_id=access.society.id,
            visit_id=visit.id,
            kind="corrected",
            actor_user_id=access.user.id,
            occurred_at=utc_now(),
        )
    )
    record_audit(
        db,
        action="gate.correct",
        entity_type="gate_visit",
        entity_id=visit.id,
        actor_user_id=access.user.id,
        society_id=access.society.id,
        details={"fields": [body.field]},
    )
    await db.commit()
    return await detail(db, access, visit_id)


async def today_numbers(db: AsyncSession, society: Society) -> GateToday:
    since = day_start(society, today(society))
    arrived_today = GateVisit.arrived_at >= since
    waiting = and_(
        GateVisit.status == "waiting",
        GateVisit.arrived_at > utc_now() - timedelta(hours=24),
        exists().where(GateVisitFlat.visit_id == GateVisit.id, GateVisitFlat.decision == "pending"),
    )
    counts = (
        await db.execute(
            select(
                func.count().filter(arrived_today),
                func.count().filter(GateVisit.status == "inside"),
                func.count().filter(waiting),
                func.count().filter(arrived_today, or_(*flag_columns().values())),
            ).where(
                GateVisit.society_id == society.id,
                or_(
                    arrived_today,
                    GateVisit.status == "inside",
                    GateVisit.arrived_at > utc_now() - timedelta(hours=24),
                ),
            )
        )
    ).one()
    return GateToday(
        entries_today=counts[0],
        inside_now=counts[1],
        waiting_now=counts[2],
        flagged_today=counts[3],
    )


async def gaps(db: AsyncSession, access: Access, since: datetime) -> list[DeviceGap]:
    if since.tzinfo is None:
        since = since.replace(tzinfo=UTC)
    numbered = (
        select(
            GateEvent.gate_device_id.label("device_id"),
            GateEvent.device_seq.label("seq"),
            func.lag(GateEvent.device_seq, 1, 0)
            .over(partition_by=GateEvent.gate_device_id, order_by=GateEvent.device_seq)
            .label("previous"),
            func.lag(GateEvent.occurred_at)
            .over(partition_by=GateEvent.gate_device_id, order_by=GateEvent.device_seq)
            .label("after"),
            GateEvent.occurred_at.label("until"),
        )
        .where(GateEvent.society_id == access.society.id, GateEvent.gate_device_id.is_not(None))
        .subquery()
    )
    rows = await db.execute(
        select(numbered, GateDevice.label)
        .join(GateDevice, GateDevice.id == numbered.c.device_id)
        .where(numbered.c.seq - numbered.c.previous > 1, numbered.c.until >= since)
        .order_by(GateDevice.label, numbered.c.device_id, numbered.c.seq)
    )
    return [
        DeviceGap(
            device_id=row.device_id,
            device_label=row.label,
            first_missing=row.previous + 1,
            last_missing=row.seq - 1,
            after=row.after,
            until=row.until,
        )
        for row in rows
    ]
