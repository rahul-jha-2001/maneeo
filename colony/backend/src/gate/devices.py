"""Gates, gate phones and what a gate phone keeps."""

import secrets
from datetime import timedelta
from uuid import UUID, uuid4

from sqlalchemy import and_, func, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import flat_labels
from src.gate.daily_help import for_gate as help_for_gate
from src.gate.dependencies import GatePhone, hash_token
from src.gate.models import Gate, GateDevice, GateEvent, GuardShift
from src.gate.passes import for_gate as passes_for_gate
from src.gate.schemas import (
    CallNumber,
    CallNumberIn,
    EnrolIn,
    EnrolOut,
    GateData,
    GateDeviceCreated,
    GateDeviceIn,
    GateDeviceOut,
    GateFlat,
    GateGuard,
    GateIn,
    GateOut,
)
from src.gate.visits import lock_visit, visit_flats
from src.identity.models import User
from src.properties.access import Access
from src.properties.models import FlatUser, Society, SocietyRole
from src.shared.audit import record_audit
from src.shared.errors import Conflict, NotFound, Unauthorized
from src.shared.models import utc_now

CODE_LIFETIME = timedelta(minutes=15)


async def lock_device(db: AsyncSession, device_id: UUID) -> None:
    """Makes requests from one phone take turns, and re-checks it was not just revoked."""
    revoked_at = (
        await db.execute(
            select(GateDevice.revoked_at)
            .where(GateDevice.id == device_id)
            .with_for_update(key_share=True)
        )
    ).scalar_one()
    if revoked_at is not None:
        raise Unauthorized("gate_token_invalid", "This phone is not allowed at the gate")


# ---- Office ----
async def list_gates(db: AsyncSession, access: Access) -> list[GateOut]:
    gates = await db.scalars(
        select(Gate).where(Gate.society_id == access.society.id).order_by(Gate.name)
    )
    return [GateOut.model_validate(g) for g in gates]


async def create_gate(db: AsyncSession, access: Access, body: GateIn) -> GateOut:
    gate = Gate(id=uuid4(), society_id=access.society.id, name=body.name, is_active=True)
    db.add(gate)
    try:
        await db.flush()
    except IntegrityError as error:
        raise Conflict("gate_name_taken", "A gate with this name already exists") from error
    _audit(db, access, "gate.create", "gate", gate.id, {"fields": ["name"]})
    await db.commit()
    return GateOut.model_validate(gate)


def _audit(
    db: AsyncSession,
    access: Access,
    action: str,
    entity_type: str,
    entity_id: UUID,
    details: dict[str, list[str] | str] | None = None,
) -> None:
    record_audit(
        db,
        action=action,
        entity_type=entity_type,
        entity_id=entity_id,
        actor_user_id=access.user.id,
        society_id=access.society.id,
        details=dict(details or {}),
    )


def _device_out(device: GateDevice) -> GateDeviceOut:
    state = "revoked" if device.revoked_at else "active" if device.token_hash else "waiting"
    return GateDeviceOut.model_validate(
        {
            "id": device.id,
            "gate_id": device.gate_id,
            "label": device.label,
            "state": state,
            "last_seen_at": device.last_seen_at,
        }
    )


async def list_devices(db: AsyncSession, access: Access) -> list[GateDeviceOut]:
    devices = await db.scalars(
        select(GateDevice)
        .where(GateDevice.society_id == access.society.id)
        .order_by(GateDevice.created_at.desc())
    )
    return [_device_out(d) for d in devices]


async def create_device(db: AsyncSession, access: Access, body: GateDeviceIn) -> GateDeviceCreated:
    gate = await db.scalar(
        select(Gate).where(
            Gate.society_id == access.society.id, Gate.id == body.gate_id, Gate.is_active
        )
    )
    if gate is None:
        raise NotFound("gate_not_found", "Gate not found")
    code = secrets.token_urlsafe(24)  # 32 characters
    expires = utc_now() + CODE_LIFETIME
    device = GateDevice(
        id=uuid4(),
        society_id=access.society.id,
        gate_id=gate.id,
        label=body.label,
        enrol_code_hash=hash_token(code),
        enrol_expires_at=expires,
        enrolled_by_user_id=access.user.id,
    )
    db.add(device)
    _audit(db, access, "gate.device_create", "gate_device", device.id)
    await db.commit()
    return GateDeviceCreated(
        **_device_out(device).model_dump(), enrol_code=code, enrol_expires_at=expires
    )


async def revoke_device(db: AsyncSession, access: Access, device_id: UUID) -> GateDeviceOut:
    device = await db.scalar(
        select(GateDevice)
        .where(GateDevice.society_id == access.society.id, GateDevice.id == device_id)
        .with_for_update()
    )
    if device is None:
        raise NotFound("device_not_found", "Gate phone not found")
    if device.revoked_at is None:
        device.revoked_at = utc_now()
        device.enrol_code_hash = None
        await db.execute(
            update(GuardShift)
            .where(GuardShift.gate_device_id == device.id, GuardShift.ended_at.is_(None))
            .values(ended_at=func.greatest(GuardShift.started_at, device.revoked_at))
        )
        _audit(db, access, "gate.device_revoke", "gate_device", device.id)
    await db.commit()
    return _device_out(device)


# ---- The gate phone ----
async def enrol(db: AsyncSession, body: EnrolIn) -> EnrolOut:
    # The row lock makes a second use wait, then find the code gone.
    device = await db.scalar(
        select(GateDevice)
        .where(
            GateDevice.enrol_code_hash == hash_token(body.enrol_code),
            GateDevice.enrol_expires_at > utc_now(),
            GateDevice.revoked_at.is_(None),
        )
        .with_for_update()
    )
    if device is None:
        raise Unauthorized("invalid_enrol_code", "This code does not work. Make a new one")
    token = secrets.token_urlsafe(32)  # 43 characters
    device.token_hash = hash_token(token)
    device.enrol_code_hash = None
    device.enrol_expires_at = None
    gate = await db.get_one(Gate, device.gate_id)
    society = await db.get_one(Society, device.society_id)
    await db.commit()
    return EnrolOut(
        token=token,
        device_id=device.id,
        gate_id=gate.id,
        gate_name=gate.name,
        society_id=society.id,
        society_name=society.name,
    )


async def gate_data(db: AsyncSession, phone: GatePhone) -> GateData:
    society = phone.society
    phone.device.last_seen_at = utc_now()
    await db.commit()

    guards = await db.execute(
        select(SocietyRole.id, User.display_name)
        .join(User, User.id == SocietyRole.user_id)
        .where(
            SocietyRole.society_id == society.id,
            SocietyRole.role == "guard",
            SocietyRole.status == "active",
        )
        .order_by(User.display_name)
    )
    labels = await flat_labels(db, society.id)
    residents = await db.execute(
        select(
            FlatUser.flat_id,
            User.display_name,
            FlatUser.lives_here,
            FlatUser.approves_visitors,
            and_(User.is_active, User.has_joined),
        )
        .join(User, User.id == FlatUser.user_id)
        .where(FlatUser.society_id == society.id, FlatUser.status == "active")
        .order_by(FlatUser.created_at, User.display_name)
    )
    names: dict[UUID, list[str]] = {}
    can_ask: set[UUID] = set()
    for flat_id, name, lives_here, approves, uses_app in residents:
        if lives_here:
            names.setdefault(flat_id, []).append(name)
        if approves and uses_app:
            can_ask.add(flat_id)
    last_seq = await db.scalar(
        select(func.max(GateEvent.device_seq)).where(GateEvent.gate_device_id == phone.device.id)
    )
    return GateData(
        server_time=utc_now(),
        visitor_response_seconds=society.visitor_response_seconds,
        last_device_seq=last_seq or 0,
        guards=[GateGuard(role_id=g.id, name=g.display_name) for g in guards],
        flats=[
            GateFlat(
                id=flat_id,
                label=label,
                resident_names=names.get(flat_id, []),
                can_ask_in_app=flat_id in can_ask,
            )
            for flat_id, label in labels.items()
        ],
        passes=await passes_for_gate(db, society.id),
        daily_help=await help_for_gate(db, society.id),
    )


async def call_number(db: AsyncSession, phone: GatePhone, body: CallNumberIn) -> CallNumber:
    society_id = phone.society.id
    open_shift = await db.scalar(
        select(GuardShift.id).where(
            GuardShift.id == body.shift_id,
            GuardShift.gate_device_id == phone.device.id,
            GuardShift.ended_at.is_(None),
        )
    )
    if open_shift is None:
        raise Conflict("no_open_shift", "Start a shift first")
    visit = await lock_visit(db, society_id, body.visit_id)
    row = (await visit_flats(db, visit.id)).get(body.flat_id) if visit else None
    if visit is None or row is None:
        raise NotFound("visit_not_found", "Visit not found")
    if visit.status != "waiting" or row.decision not in ("pending", "no_response"):
        raise Conflict("not_waiting", "This visitor is no longer waiting")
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
    record_audit(
        db,
        action="gate.call_number",
        entity_type="flat_user",
        entity_id=person.id,
        actor_user_id=None,
        society_id=society_id,
        details={
            "visit_id": str(visit.id),
            "flat_id": str(body.flat_id),
            "shift_id": str(body.shift_id),
            "device_id": str(phone.device.id),
        },
    )
    await db.commit()
    return CallNumber(name=person.display_name, phone=person.phone)
