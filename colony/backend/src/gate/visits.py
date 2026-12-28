"""Visits as residents and the gate phone use them."""

from collections.abc import Collection
from datetime import timedelta
from uuid import UUID

from sqlalchemy import ColumnElement, and_, exists, false, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate import messages
from src.gate.common import day_start, flat_labels, user_names
from src.gate.dependencies import GatePhone
from src.gate.models import GateEvent, GateVisit, GateVisitFlat, GuardShift
from src.gate.schemas import CheckIn, DecisionIn, VisitOut
from src.gate.views import visit_outs
from src.identity.models import User
from src.properties.access import Access
from src.properties.models import FlatUser, Society
from src.shared.config import get_settings
from src.shared.errors import Conflict, Forbidden, NotFound
from src.shared.models import utc_now
from src.shared.paging import Cursor
from src.shared.schemas import Page

LIST_OPEN_FOR = timedelta(hours=24)
SHIFT_LIST_MAX = 300
# The phone counts the seconds too, and may be a little ahead.
CLOCK_SLACK = timedelta(seconds=3)


def next_status(current: str, decisions: Collection[str]) -> str:
    if current in ("inside", "left"):
        return current
    if "approved" in decisions:
        return "approved"
    if decisions and all(d == "refused" for d in decisions):
        return "refused"
    return "waiting"


async def lock_visit(db: AsyncSession, society_id: UUID, visit_id: UUID) -> GateVisit | None:
    """Every change to a visit or its flats holds this lock."""
    visit: GateVisit | None = await db.scalar(
        select(GateVisit)
        .where(GateVisit.society_id == society_id, GateVisit.id == visit_id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    return visit


async def visit_flats(db: AsyncSession, visit_id: UUID) -> dict[UUID, GateVisitFlat]:
    rows = await db.scalars(
        select(GateVisitFlat)
        .where(GateVisitFlat.visit_id == visit_id)
        .execution_options(populate_existing=True)
    )
    return {row.flat_id: row for row in rows}


async def may_phone(db: AsyncSession, society: Society, visit: GateVisit, flat_id: UUID) -> bool:
    """A phone call is the backup: once the time for the app is over, or when nobody who
    approves visitors for this flat has the app."""
    wait = timedelta(seconds=society.visitor_response_seconds) - CLOCK_SLACK
    if utc_now() >= visit.arrived_at + wait:
        return True
    has_app = await db.scalar(
        select(FlatUser.id)
        .join(User, User.id == FlatUser.user_id)
        .where(
            FlatUser.society_id == society.id,
            FlatUser.flat_id == flat_id,
            FlatUser.status == "active",
            FlatUser.approves_visitors,
            User.is_active,
            User.has_joined,
        )
        .limit(1)
    )
    return has_app is None


# ---- Residents ----
def _visible_rows(access: Access) -> ColumnElement[bool]:
    """Rows of my flats for visits that arrived on or after the day I joined."""
    return or_(
        false(),
        *(
            and_(
                GateVisitFlat.flat_id == o.flat_id,
                GateVisit.arrived_at >= day_start(access.society, o.starts_on),
            )
            for o in access.homes
        ),
    )


async def _shown_flats(
    db: AsyncSession, access: Access, visit_ids: Collection[UUID]
) -> dict[UUID, set[UUID]]:
    rows = await db.execute(
        select(GateVisitFlat.visit_id, GateVisitFlat.flat_id)
        .join(GateVisit, GateVisit.id == GateVisitFlat.visit_id)
        .where(
            GateVisit.society_id == access.society.id,
            GateVisit.id.in_(visit_ids),
            _visible_rows(access),
        )
    )
    shown: dict[UUID, set[UUID]] = {}
    for visit_id, flat_id in rows:
        shown.setdefault(visit_id, set()).add(flat_id)
    return shown


async def list_mine(
    db: AsyncSession, access: Access, before: Cursor | None, limit: int
) -> Page[VisitOut]:
    query = select(GateVisit).where(
        GateVisit.society_id == access.society.id,
        exists().where(GateVisitFlat.visit_id == GateVisit.id, _visible_rows(access)),
    )
    if before is not None:
        query = query.where(before.older(GateVisit.arrived_at, GateVisit.id))
    query = query.order_by(GateVisit.arrived_at.desc(), GateVisit.id.desc())
    visits = (await db.scalars(query.limit(limit + 1))).all()
    page = visits[:limit]
    shown = await _shown_flats(db, access, [v.id for v in page])
    return Page(
        items=await visit_outs(db, access.society, page, shown),
        next_before=str(Cursor(page[-1].arrived_at, page[-1].id)) if len(visits) > limit else None,
    )


async def get_mine(db: AsyncSession, access: Access, visit_id: UUID) -> VisitOut:
    visit = await db.scalar(
        select(GateVisit).where(GateVisit.society_id == access.society.id, GateVisit.id == visit_id)
    )
    shown = await _shown_flats(db, access, [visit_id])
    if visit is None or visit_id not in shown:
        raise NotFound("visit_not_found", "Visit not found")
    return (await visit_outs(db, access.society, [visit], shown))[0]


async def _locked_row(
    db: AsyncSession, access: Access, visit_id: UUID, flat_id: UUID, allowed: set[UUID]
) -> tuple[GateVisit, GateVisitFlat]:
    visit = await lock_visit(db, access.society.id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if flat_id not in allowed:
        raise Forbidden("not_your_flat", "Only the people of that flat can do this")
    row = (await visit_flats(db, visit.id)).get(flat_id)
    flat_user = access.home_in(flat_id)
    assert flat_user is not None  # flat_id is in ``allowed``
    if row is None or visit.arrived_at < day_start(access.society, flat_user.starts_on):
        raise NotFound("visit_not_found", "Visit not found")
    return visit, row


async def decide(db: AsyncSession, access: Access, visit_id: UUID, body: DecisionIn) -> VisitOut:
    visit, row = await _locked_row(db, access, visit_id, body.flat_id, access.approver_flat_ids)
    repeated = row.decision == body.decision and row.decided_by_user_id == access.user.id
    if not repeated:
        if row.decision not in ("pending", "no_response"):
            names = await user_names(db, [row.decided_by_user_id])
            decided_by = names.get(row.decided_by_user_id) if row.decided_by_user_id else None
            raise Conflict(
                "already_answered",
                "Someone has already answered",
                {"decided_by": decided_by, "decision": row.decision},
            )
        if visit.status == "left":
            raise Conflict("visit_ended", "This visitor has already left")
        row.decision = body.decision
        row.decided_via = "app"
        row.decided_by_user_id = access.user.id
        row.decided_at = utc_now()
        db.add(
            GateEvent(
                society_id=access.society.id,
                visit_id=visit.id,
                kind=body.decision,
                flat_id=body.flat_id,
                actor_user_id=access.user.id,
                occurred_at=row.decided_at,
            )
        )
        await db.flush()
        rows = await db.scalars(
            select(GateVisitFlat.decision).where(GateVisitFlat.visit_id == visit.id)
        )
        visit.status = next_status(visit.status, rows.all())
    await db.commit()
    return await get_mine(db, access, visit_id)


async def check(db: AsyncSession, access: Access, visit_id: UUID, body: CheckIn) -> VisitOut:
    # Only flats of this visit that I can see at all, so strangers get "not found".
    if visit_id not in await _shown_flats(db, access, [visit_id]):
        raise NotFound("visit_not_found", "Visit not found")
    lives_in = {o.flat_id for o in access.homes if o.lives_here}
    visit, row = await _locked_row(db, access, visit_id, body.flat_id, lives_in)
    if row.decided_via != "phone_call":
        raise Conflict("not_phone_approval", "Only phone answers need checking")
    if row.resident_check != body.check:
        if row.resident_check == "disputed":
            raise Conflict("already_checked", "This entry was already disputed")
        row.resident_check = body.check
        row.resident_check_by_user_id = access.user.id
        row.resident_check_at = utc_now()
        db.add(
            GateEvent(
                society_id=access.society.id,
                visit_id=visit.id,
                kind=body.check,
                flat_id=body.flat_id,
                actor_user_id=access.user.id,
                occurred_at=row.resident_check_at,
            )
        )
        if body.check == "disputed":
            labels = await flat_labels(db, access.society.id, [body.flat_id])
            await messages.visit_disputed(db, access.society.id, visit.id, labels[body.flat_id])
    await db.commit()
    return await get_mine(db, access, visit_id)


# ---- The gate phone ----
async def list_for_gate(db: AsyncSession, phone: GatePhone) -> list[VisitOut]:
    now = utc_now()
    hour_ago = now - timedelta(hours=1)
    query = select(GateVisit).where(
        GateVisit.society_id == phone.society.id,
        or_(
            GateVisit.status == "inside",
            and_(
                GateVisit.status.in_(["waiting", "approved"]),
                GateVisit.arrived_at > now - LIST_OPEN_FOR,
            ),
            and_(GateVisit.status == "left", GateVisit.left_at > hour_ago),
            and_(
                GateVisit.status == "refused",
                exists().where(
                    GateVisitFlat.visit_id == GateVisit.id, GateVisitFlat.decided_at > hour_ago
                ),
            ),
        ),
    )
    visits = (await db.scalars(query.order_by(GateVisit.arrived_at.desc()))).all()
    return await visit_outs(db, phone.society, visits)


async def list_for_shift(db: AsyncSession, phone: GatePhone, shift_id: UUID) -> list[VisitOut]:
    """Everyone this shift let in, turned away or let out, newest first."""
    # The guard on duty may look back at their own shift, not at another guard's.
    shift = await db.scalar(
        select(GuardShift.id).where(
            GuardShift.id == shift_id,
            GuardShift.gate_device_id == phone.device.id,
            GuardShift.ended_at.is_(None),
        )
    )
    if shift is None:
        raise NotFound("shift_not_found", "Shift not found")
    touched = select(GateEvent.visit_id).where(
        GateEvent.gate_device_id == phone.device.id, GateEvent.guard_shift_id == shift_id
    )
    visits = await db.scalars(
        select(GateVisit)
        .where(GateVisit.society_id == phone.society.id, GateVisit.id.in_(touched))
        .order_by(GateVisit.arrived_at.desc(), GateVisit.id.desc())
        .limit(SHIFT_LIST_MAX)
    )
    return await visit_outs(db, phone.society, visits.all())


async def add_photo(db: AsyncSession, phone: GatePhone, visit_id: UUID, data: bytes) -> VisitOut:
    visit = await lock_visit(db, phone.society.id, visit_id)
    if visit is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.photo_file_id is None and visit.purged_at is None:
        stored = await files.store_image(
            db, society_id=phone.society.id, purpose="visitor", data=data, user_id=None
        )
        visit.photo_file_id = stored.id
    await db.commit()
    return (await visit_outs(db, phone.society, [visit]))[0]


def max_photo_bytes() -> int:
    return get_settings().MAX_UPLOAD_BYTES
