"""Guest passes."""

from datetime import datetime, timedelta
from uuid import UUID

from sqlalchemy import ColumnElement, and_, exists, false, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import day_start, new_code, require_flats
from src.gate.models import VisitorPass
from src.gate.schemas import GatePass, PassIn, PassOut
from src.properties.access import Access
from src.properties.models import FlatUser
from src.shared.errors import Conflict, Forbidden, NotFound, Unprocessable
from src.shared.models import utc_now

MAX_LENGTH = timedelta(days=30)
LIST_FOR = timedelta(days=30)
CODE_TRIES = 20


def maker_still_approves() -> ColumnElement[bool]:
    """A pass stops working when its maker moves out or may no longer approve visitors."""
    return exists().where(
        FlatUser.society_id == VisitorPass.society_id,
        FlatUser.flat_id == VisitorPass.flat_id,
        FlatUser.user_id == VisitorPass.created_by_user_id,
        FlatUser.status == "active",
        FlatUser.approves_visitors,
    )


async def lock_pass(
    db: AsyncSession, society_id: UUID, pass_id: UUID
) -> tuple[VisitorPass, bool] | None:
    """The pass, locked, and whether its maker may still let people in."""
    row = await db.scalar(
        select(VisitorPass)
        .where(VisitorPass.society_id == society_id, VisitorPass.id == pass_id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    if row is None:
        return None
    allowed = await db.scalar(
        select(maker_still_approves()).select_from(VisitorPass).where(VisitorPass.id == row.id)
    )
    return row, bool(allowed)


def is_usable(row: VisitorPass, at: datetime) -> bool:
    """``finished`` passes are caught by the count or the dates."""
    return (
        row.status != "cancelled"
        and row.used_entries < row.max_entries
        and row.valid_from <= at <= row.valid_until
    )


def use_entry(row: VisitorPass) -> None:
    row.used_entries += 1
    if row.used_entries >= row.max_entries:
        row.status = "finished"


def _out(row: VisitorPass) -> PassOut:
    status = row.status
    ran_out = row.used_entries >= row.max_entries
    if status != "cancelled" and not ran_out and row.valid_until < utc_now():
        status = "expired"
    return PassOut.model_validate(
        {name: getattr(row, name) for name in PassOut.model_fields if name != "status"}
        | {"status": status}
    )


def _mine(access: Access) -> ColumnElement[bool]:
    """Passes of my flats made since I joined them."""
    return or_(
        false(),
        *(
            and_(
                VisitorPass.flat_id == o.flat_id,
                VisitorPass.created_at >= day_start(access.society, o.starts_on),
            )
            for o in access.homes
        ),
    )


async def list_mine(db: AsyncSession, access: Access) -> list[PassOut]:
    rows = await db.scalars(
        select(VisitorPass)
        .where(
            VisitorPass.society_id == access.society.id,
            VisitorPass.created_at >= utc_now() - LIST_FOR,
            _mine(access),
        )
        .order_by(VisitorPass.created_at.desc())
    )
    return [_out(row) for row in rows]


async def _saved(db: AsyncSession, access: Access, pass_id: UUID) -> PassOut | None:
    row = await db.get(VisitorPass, pass_id)
    if row is None:
        return None
    if row.society_id != access.society.id or row.created_by_user_id != access.user.id:
        raise Conflict("id_taken", "This pass id is already used")
    return _out(row)


async def create(db: AsyncSession, access: Access, body: PassIn) -> PassOut:
    society_id = access.society.id
    await require_flats(db, society_id, [body.flat_id])
    if body.flat_id not in access.approver_flat_ids:
        raise Forbidden("not_approver", "Only someone who approves visitors can do this")
    if saved := await _saved(db, access, body.id):
        return saved
    if not (
        body.valid_from < body.valid_until <= body.valid_from + MAX_LENGTH
        and body.valid_until > utc_now()
    ):
        raise Unprocessable("invalid_dates", "Choose a time in the future, at most 30 days long")

    for _ in range(CODE_TRIES):
        code = new_code(6)
        row = VisitorPass(
            **body.model_dump(),
            society_id=society_id,
            created_by_user_id=access.user.id,
            code=code,
            used_entries=0,
            status="active",
        )
        try:
            async with db.begin_nested():
                await db.execute(
                    update(VisitorPass)
                    .where(
                        VisitorPass.society_id == society_id,
                        VisitorPass.code == code,
                        VisitorPass.status == "active",
                        VisitorPass.valid_until < utc_now(),
                    )
                    .values(status="finished")
                )
                db.add(row)
        except IntegrityError:
            if saved := await _saved(db, access, body.id):
                return saved
            continue
        await db.commit()
        return _out(row)
    raise Conflict("no_free_code", "Could not make a code. Try again")


async def cancel(db: AsyncSession, access: Access, pass_id: UUID) -> PassOut:
    row = await db.scalar(
        select(VisitorPass)
        .where(
            VisitorPass.society_id == access.society.id, VisitorPass.id == pass_id, _mine(access)
        )
        .with_for_update()
    )
    if row is None:
        raise NotFound("pass_not_found", "Pass not found")
    if row.flat_id not in access.approver_flat_ids:
        raise Forbidden("not_approver", "Only someone who approves visitors can do this")
    if row.status == "active":
        row.status = "cancelled"
    await db.commit()
    return _out(row)


def _gate_pass(row: VisitorPass) -> GatePass:
    return GatePass(
        id=row.id,
        code=row.code,
        flat_id=row.flat_id,
        visitor_name=row.visitor_name,
        valid_from=row.valid_from,
        valid_until=row.valid_until,
        entries_left=row.max_entries - row.used_entries,
    )


async def lookup_by_code(
    db: AsyncSession, society_id: UUID, code: str, at: datetime
) -> tuple[GatePass | None, str | None, str | None]:
    """Return ``(pass, None, None)`` if usable now, else ``(None, error_code, message)``."""
    rows = (
        await db.execute(
            select(VisitorPass, maker_still_approves())
            .where(VisitorPass.society_id == society_id, VisitorPass.code == code)
            .order_by(VisitorPass.created_at.desc())
        )
    ).all()
    for guest_pass, allowed in rows:
        if allowed and is_usable(guest_pass, at):
            return _gate_pass(guest_pass), None, None
    for guest_pass, allowed in rows:
        if not allowed or guest_pass.status == "cancelled" or guest_pass.valid_until < at:
            continue
        if guest_pass.used_entries >= guest_pass.max_entries:
            return None, "pass_used", "This pass has already been used"
        if guest_pass.status == "active" and guest_pass.valid_from > at:
            return None, "pass_not_yet", "This pass is not active yet"
    return None, "code_not_found", "This code does not work"
