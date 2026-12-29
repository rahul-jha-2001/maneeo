"""What the entry desk loads, looks up and calls."""

from datetime import timedelta
from uuid import UUID

from sqlalchemy import and_, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import flat_labels, lock_visit, may_phone, visit_flats
from src.gate.daily_help import lookup_by_code as help_by_code
from src.gate.models import Gate, GateVisit, GuardShift
from src.gate.passes import lookup_by_code as pass_by_code
from src.gate.schemas import (
    CallNumber,
    CallNumberIn,
    CodeIn,
    GateCodeOut,
    GateDesk,
    GateFlat,
    GateOut,
    KnownVisitorOut,
)
from src.gate.shifts import open_shift_out
from src.identity.models import User
from src.identity.phone import normalize_in_phone
from src.properties.access import Access
from src.properties.models import FlatUser
from src.shared.errors import Conflict, NotFound, TooManyRequests
from src.shared.models import AuditEvent, utc_now

WRONG_CODE_LIMIT = 10
WRONG_CODE_WINDOW = timedelta(minutes=10)
WRONG_CODE_ACTION = "gate.wrong_code"


async def desk(db: AsyncSession, access: Access) -> GateDesk:
    society_id = access.society.id
    gates = await db.scalars(
        select(Gate).where(Gate.society_id == society_id, Gate.is_active).order_by(Gate.name)
    )
    labels = await flat_labels(db, society_id)
    residents = await db.execute(
        select(
            FlatUser.flat_id,
            User.display_name,
            FlatUser.lives_here,
            FlatUser.approves_visitors,
            and_(User.is_active, User.has_joined),
        )
        .join(User, User.id == FlatUser.user_id)
        .where(FlatUser.society_id == society_id, FlatUser.status == "active")
        .order_by(FlatUser.created_at, User.display_name)
    )
    names: dict[UUID, list[str]] = {}
    can_ask: set[UUID] = set()
    for flat_id, name, lives_here, approves, uses_app in residents:
        if lives_here:
            names.setdefault(flat_id, []).append(name)
        if approves and uses_app:
            can_ask.add(flat_id)
    return GateDesk(
        server_time=utc_now(),
        shift=await open_shift_out(db, society_id, access.user.id),
        gates=[GateOut.model_validate(g) for g in gates],
        flats=[
            GateFlat(
                id=flat_id,
                label=label,
                resident_names=names.get(flat_id, []),
                can_ask_in_app=flat_id in can_ask,
            )
            for flat_id, label in labels.items()
        ],
    )


async def lookup_code(db: AsyncSession, access: Access, body: CodeIn) -> GateCodeOut:
    society_id, user_id = access.society.id, access.user.id
    await db.execute(select(User.id).where(User.id == user_id).with_for_update())
    now = utc_now()
    failures = await db.scalar(
        select(func.count())
        .select_from(AuditEvent)
        .where(
            AuditEvent.society_id == society_id,
            AuditEvent.actor_user_id == user_id,
            AuditEvent.action == WRONG_CODE_ACTION,
            AuditEvent.created_at > now - WRONG_CODE_WINDOW,
        )
    )
    if (failures or 0) >= WRONG_CODE_LIMIT:
        raise TooManyRequests("too_many_codes", "Too many wrong codes. Try again later")

    error_code: str | None = None
    message: str | None = None
    if len(body.code) == 6:
        guest_pass, error_code, message = await pass_by_code(db, society_id, body.code, now)
        if guest_pass is not None:
            return GateCodeOut(visitor_pass=guest_pass)
    else:
        helper = await help_by_code(db, society_id, body.code)
        if helper is not None:
            return GateCodeOut(daily_help=helper)
        error_code, message = "code_not_found", "This code does not work"

    assert error_code is not None and message is not None
    db.add(
        AuditEvent(
            society_id=society_id,
            actor_user_id=user_id,
            action=WRONG_CODE_ACTION,
            entity_type="society",
            entity_id=society_id,
            details={"reason": error_code},
            created_at=now,
        )
    )
    await db.commit()
    raise NotFound(error_code, message)


async def known_visitor(db: AsyncSession, access: Access, phone: str) -> KnownVisitorOut:
    normalized = normalize_in_phone(phone)
    visit = await db.scalar(
        select(GateVisit)
        .where(
            GateVisit.society_id == access.society.id,
            GateVisit.visitor_phone == normalized,
            GateVisit.purged_at.is_(None),
        )
        .order_by(GateVisit.arrived_at.desc(), GateVisit.id.desc())
        .limit(1)
    )
    if visit is None:
        raise NotFound("visitor_not_found", "No previous visit with this number")
    return KnownVisitorOut(
        visitor_name=visit.visitor_name,
        company=visit.company,
        vehicle_number=visit.vehicle_number,
    )


async def call_number(
    db: AsyncSession, access: Access, shift: GuardShift, visit_id: UUID, body: CallNumberIn
) -> CallNumber:
    society_id = access.society.id
    visit = await lock_visit(db, society_id, visit_id)
    row = (await visit_flats(db, visit.id)).get(body.flat_id) if visit else None
    if visit is None or row is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.status != "waiting" or row.decision not in ("pending", "no_response"):
        raise Conflict("not_waiting", "This visitor is no longer waiting")
    if not await may_phone(db, access.society, visit, body.flat_id, utc_now()):
        raise Conflict("ask_app_first", "Wait for the answer in the app first")
    person = (
        await db.execute(
            select(FlatUser.id, User.display_name, User.phone)
            .join(User, User.id == FlatUser.user_id)
            .where(
                FlatUser.society_id == society_id,
                FlatUser.flat_id == body.flat_id,
                FlatUser.status == "active",
                FlatUser.approves_visitors,
                User.phone.is_not(None),
            )
            .order_by(FlatUser.created_at, FlatUser.id)
            .limit(1)
        )
    ).one_or_none()
    if person is None or person.phone is None:
        raise NotFound("no_contact", "No number for this flat")
    db.add(
        AuditEvent(
            society_id=society_id,
            actor_user_id=access.user.id,
            action="gate.call_number",
            entity_type="flat_user",
            entity_id=person.id,
            details={
                "visit_id": str(visit.id),
                "flat_id": str(body.flat_id),
                "shift_id": str(shift.id),
            },
        )
    )
    await db.commit()
    return CallNumber(name=person.display_name, phone=person.phone)
