"""Guards, managers and admins start and end their own shifts at a gate."""

from uuid import UUID

from fastapi import Depends
from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate, GuardShift
from src.gate.schemas import ShiftIn, ShiftOut
from src.identity.models import User
from src.properties.access import Access, require
from src.shared.database import get_db_session
from src.shared.errors import Conflict, NotFound
from src.shared.models import utc_now


async def _out(db: AsyncSession, shift: GuardShift) -> ShiftOut:
    gate = await db.get_one(Gate, shift.gate_id)
    user = await db.get_one(User, shift.user_id)
    return ShiftOut(
        id=shift.id,
        gate_id=shift.gate_id,
        gate_name=gate.name,
        user_id=shift.user_id,
        guard_name=user.display_name,
        started_at=shift.started_at,
        ended_at=shift.ended_at,
    )


async def open_shift_out(db: AsyncSession, society_id: UUID, user_id: UUID) -> ShiftOut | None:
    shift = await db.scalar(
        select(GuardShift).where(
            GuardShift.society_id == society_id,
            GuardShift.user_id == user_id,
            GuardShift.ended_at.is_(None),
        )
    )
    return await _out(db, shift) if shift is not None else None


async def end_for_user(db: AsyncSession, user_id: UUID, *, society_id: UUID | None = None) -> None:
    """Close open shifts when a person loses gate_entry or leaves the app."""
    now = utc_now()
    query = update(GuardShift).where(GuardShift.user_id == user_id, GuardShift.ended_at.is_(None))
    if society_id is not None:
        query = query.where(GuardShift.society_id == society_id)
    await db.execute(query.values(ended_at=func.greatest(GuardShift.started_at, now)))


async def require_open_shift(
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> GuardShift:
    shift = await db.scalar(
        select(GuardShift).where(
            GuardShift.society_id == access.society.id,
            GuardShift.user_id == access.user.id,
            GuardShift.ended_at.is_(None),
        )
    )
    if shift is None:
        raise Conflict("no_open_shift", "Start your shift first")
    return shift


async def start(db: AsyncSession, access: Access, body: ShiftIn) -> ShiftOut:
    society_id, user_id = access.society.id, access.user.id
    # Locking the person serializes concurrent shift starts so uq_guard_shifts_open never 500s.
    await db.execute(select(User.id).where(User.id == user_id).with_for_update())

    saved = await db.get(GuardShift, body.id, populate_existing=True)
    if saved is not None:
        if saved.society_id != society_id or saved.user_id != user_id:
            raise Conflict("id_taken", "This shift id is already used")
        return await _out(db, saved)

    gate = await db.scalar(
        select(Gate).where(Gate.society_id == society_id, Gate.id == body.gate_id, Gate.is_active)
    )
    if gate is None:
        raise NotFound("gate_not_found", "Gate not found")

    now = utc_now()
    running = await db.scalar(
        select(GuardShift)
        .where(
            GuardShift.society_id == society_id,
            GuardShift.user_id == user_id,
            GuardShift.ended_at.is_(None),
        )
        .with_for_update()
    )
    if running is not None:
        running.ended_at = max(running.started_at, now)
        await db.flush()

    shift = GuardShift(
        id=body.id,
        society_id=society_id,
        user_id=user_id,
        gate_id=gate.id,
        started_at=now,
    )
    try:
        async with db.begin_nested():
            db.add(shift)
    except IntegrityError as error:
        saved = await db.get(GuardShift, body.id, populate_existing=True)
        if saved is not None and saved.society_id == society_id and saved.user_id == user_id:
            return await _out(db, saved)
        raise Conflict("id_taken", "This shift id is already used") from error
    await db.commit()
    return await _out(db, shift)


async def end(db: AsyncSession, access: Access, shift_id: UUID) -> ShiftOut:
    shift = await db.scalar(
        select(GuardShift)
        .where(
            GuardShift.id == shift_id,
            GuardShift.society_id == access.society.id,
            GuardShift.user_id == access.user.id,
        )
        .with_for_update()
    )
    if shift is None:
        raise NotFound("shift_not_found", "Shift not found")
    if shift.ended_at is None:
        shift.ended_at = max(shift.started_at, utc_now())
    await db.commit()
    return await _out(db, shift)
