"""Guards start and end shifts on the gate phone."""

import asyncio
from datetime import timedelta
from uuid import UUID

from pwdlib import PasswordHash
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import guards
from src.gate.dependencies import GatePhone
from src.gate.devices import lock_device
from src.gate.models import GuardShift
from src.gate.schemas import ShiftIn, ShiftOut
from src.properties.models import SocietyRole
from src.shared.errors import Conflict, NotFound, TooManyRequests, Unauthorized
from src.shared.models import utc_now

MAX_PIN_FAILURES = 5
LOCK_FOR = timedelta(minutes=15)
_hasher = PasswordHash.recommended()


async def _out(db: AsyncSession, shift: GuardShift) -> ShiftOut:
    names = await guards(db, [shift.role_id])
    return ShiftOut(
        id=shift.id,
        role_id=shift.role_id,
        guard_name=names[shift.role_id].name,
        started_at=shift.started_at,
        ended_at=shift.ended_at,
    )


async def _check_pin(db: AsyncSession, guard: SocietyRole, pin: str) -> None:
    """The caller holds the guard's row lock. A failure is committed before raising."""
    now = utc_now()
    locked = TooManyRequests("pin_locked", "Too many wrong PINs. Try again in 15 minutes")
    if guard.pin_locked_until is not None and guard.pin_locked_until > now:
        raise locked
    if guard.pin_hash is not None and await asyncio.to_thread(_hasher.verify, pin, guard.pin_hash):
        guard.pin_failures = 0
        guard.pin_locked_until = None
        return
    guard.pin_failures += 1
    if guard.pin_failures >= MAX_PIN_FAILURES:
        guard.pin_failures = 0
        guard.pin_locked_until = now + LOCK_FOR
        await db.commit()
        raise locked
    await db.commit()
    raise Unauthorized("wrong_pin", "Wrong PIN")


async def start(db: AsyncSession, phone: GatePhone, body: ShiftIn) -> ShiftOut:
    society_id, device_id = phone.society.id, phone.device.id
    await lock_device(db, device_id)
    saved = await db.get(GuardShift, body.id)
    if saved is not None:
        if saved.gate_device_id != device_id:
            raise Conflict("id_taken", "This shift id is already used")
        return await _out(db, saved)

    guard = await db.scalar(
        select(SocietyRole)
        .where(
            SocietyRole.society_id == society_id,
            SocietyRole.id == body.role_id,
            SocietyRole.role == "guard",
            SocietyRole.status == "active",
        )
        .with_for_update()
    )
    if guard is None:
        raise NotFound("guard_not_found", "Guard not found")
    await _check_pin(db, guard, body.pin)

    now = utc_now()
    running = await db.scalar(
        select(GuardShift).where(
            GuardShift.gate_device_id == device_id, GuardShift.ended_at.is_(None)
        )
    )
    if running is not None:
        running.ended_at = now
        await db.flush()
    shift = GuardShift(
        id=body.id,
        society_id=society_id,
        gate_device_id=device_id,
        role_id=guard.id,
        started_at=now,
    )
    db.add(shift)
    await db.commit()
    return await _out(db, shift)


async def end(db: AsyncSession, phone: GatePhone, shift_id: UUID) -> ShiftOut:
    shift = await db.scalar(
        select(GuardShift)
        .where(GuardShift.id == shift_id, GuardShift.gate_device_id == phone.device.id)
        .with_for_update()
    )
    if shift is None:
        raise NotFound("shift_not_found", "Shift not found")
    if shift.ended_at is None:
        shift.ended_at = utc_now()
    await db.commit()
    return await _out(db, shift)
