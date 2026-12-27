"""Who came to work, one row for a job and a day."""

from collections.abc import Sequence
from datetime import date, timedelta
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import Row, func, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.attendance.models import StaffAttendance
from src.attendance.schemas import AttendanceIn, AttendanceRow, AttendanceTotal, PersonAttendance
from src.gate.common import user_names
from src.identity.models import User
from src.properties.access import Access
from src.properties.common import audit, society_today
from src.properties.models import SocietyRole
from src.properties.schemas import PersonRef
from src.shared.errors import Forbidden, NotFound, Unprocessable
from src.shared.models import utc_now

_LONGEST = timedelta(hours=24)


def _month_days(month: str) -> tuple[date, date]:
    first = date.fromisoformat(f"{month}-01")
    return first, (first + timedelta(days=32)).replace(day=1) - timedelta(days=1)


async def _roles_between(
    db: AsyncSession, society_id: UUID, first: date, last: date
) -> Sequence[Row[SocietyRole, User]]:
    """Jobs held on any day from ``first`` to ``last``."""
    rows = await db.execute(
        select(SocietyRole, User)
        .join(User, User.id == SocietyRole.user_id)
        .where(
            SocietyRole.society_id == society_id,
            SocietyRole.starts_on <= last,
            or_(SocietyRole.ends_on.is_(None), SocietyRole.ends_on >= first),
        )
        .order_by(User.display_name, SocietyRole.role, SocietyRole.id)
    )
    return rows.all()


def _row(
    role: SocietyRole, person: User, saved: StaffAttendance | None, names: dict[UUID, str]
) -> AttendanceRow:
    marker = saved.marked_by_user_id if saved else None
    return AttendanceRow.model_validate(
        {
            "role_id": role.id,
            "user_id": person.id,
            "name": person.display_name,
            "role": role.role,
            "came_at": saved.came_at if saved else None,
            "left_at": saved.left_at if saved else None,
            "note": saved.note if saved else None,
            "marked_by": PersonRef(id=marker, name=names[marker]) if marker else None,
        }
    )


async def day_rows(db: AsyncSession, access: Access, day: date | None) -> list[AttendanceRow]:
    today = society_today(access.society)
    day = day or today
    if day > today:
        raise Unprocessable("future_date", "The date has not come yet")
    society_id = access.society.id
    saved = {
        a.role_id: a
        for a in await db.scalars(
            select(StaffAttendance).where(
                StaffAttendance.society_id == society_id, StaffAttendance.work_date == day
            )
        )
    }
    names = await user_names(db, {a.marked_by_user_id for a in saved.values()})
    return [
        _row(role, person, saved.get(role.id), names)
        for role, person in await _roles_between(db, society_id, day, day)
    ]


def _check_times(access: Access, day: date, body: AttendanceIn) -> None:
    came, left = body.came_at, body.left_at
    if came is None:
        if left is not None:
            raise Unprocessable("came_at_required", "Write when they came first")
        return
    if came.astimezone(ZoneInfo(access.society.timezone)).date() != day:
        raise Unprocessable("wrong_day", "The time they came must be on this day")
    if left is not None and not came <= left <= came + _LONGEST:
        raise Unprocessable("invalid_left_at", "They must leave within 24 hours of coming")
    if max(came, left or came) > utc_now():
        raise Unprocessable("future_time", "That time has not come yet")


async def save(
    db: AsyncSession, access: Access, role_id: UUID, day: date, body: AttendanceIn
) -> AttendanceRow:
    society_id = access.society.id
    found = (
        await db.execute(
            select(SocietyRole, User)
            .join(User, User.id == SocietyRole.user_id)
            .where(SocietyRole.society_id == society_id, SocietyRole.id == role_id)
        )
    ).one_or_none()
    if found is None:
        raise NotFound("society_role_not_found", "Staff member not found")
    role, person = found
    if role.user_id == access.user.id and not access.can("admins"):
        raise Forbidden("own_attendance", "Someone else has to mark your attendance")
    if day > society_today(access.society):
        raise Unprocessable("future_date", "The date has not come yet")
    if day < role.starts_on or (role.ends_on is not None and day > role.ends_on):
        raise Unprocessable("not_working_then", "They did not have this job on that day")
    _check_times(access, day, body)

    saved = await db.scalar(
        select(StaffAttendance)
        .where(StaffAttendance.role_id == role_id, StaffAttendance.work_date == day)
        .with_for_update()
    )
    if body.came_at is None and body.note is None:
        if saved is not None:
            await db.delete(saved)
            audit(
                db, access, "attendance.removed", "attendance", saved.id,
                role_id=str(role_id), day=str(day),
            )  # fmt: skip
        return _row(role, person, None, {})
    values = {**body.model_dump(), "marked_by_user_id": access.user.id}
    new = insert(StaffAttendance).values(
        society_id=society_id, role_id=role_id, work_date=day, **values
    )
    # Two phones saving the same day must not fail; the later one wins.
    row = (
        await db.scalars(
            new.on_conflict_do_update(
                index_elements=[StaffAttendance.role_id, StaffAttendance.work_date],
                set_={**values, "updated_at": utc_now()},
            ).returning(StaffAttendance),
            execution_options={"populate_existing": True},
        )
    ).one()
    audit(db, access, "attendance.saved", "attendance", row.id, role_id=str(role_id), day=str(day))
    return _row(role, person, row, {access.user.id: access.user.name})


async def month_rows(db: AsyncSession, access: Access, month: str | None) -> list[AttendanceTotal]:
    first, last = _month_days(month or f"{society_today(access.society):%Y-%m}")
    society_id = access.society.id
    seconds = func.extract("epoch", StaffAttendance.left_at - StaffAttendance.came_at)
    totals = {
        row.role_id: row
        for row in await db.execute(
            select(
                StaffAttendance.role_id,
                func.count(StaffAttendance.came_at).label("days"),
                func.coalesce(func.sum(seconds), 0).label("seconds"),
            )
            .where(
                StaffAttendance.society_id == society_id,
                StaffAttendance.work_date.between(first, last),
            )
            .group_by(StaffAttendance.role_id)
        )
    }
    return [
        AttendanceTotal.model_validate(
            {
                "role_id": role.id,
                "user_id": person.id,
                "name": person.display_name,
                "role": role.role,
                "days_came": totals[role.id].days if role.id in totals else 0,
                "minutes": int(totals[role.id].seconds // 60) if role.id in totals else 0,
            }
        )
        for role, person in await _roles_between(db, society_id, first, last)
    ]


async def person_month(db: AsyncSession, access: Access, user_id: UUID) -> PersonAttendance | None:
    """This month, for the person's own page. None when they have no job now."""
    if user_id != access.user.id and not access.can("staff"):
        return None
    jobs = select(SocietyRole.id).where(
        SocietyRole.society_id == access.society.id, SocietyRole.user_id == user_id
    )
    if await db.scalar(jobs.where(SocietyRole.status == "active").limit(1)) is None:
        return None
    month = f"{society_today(access.society):%Y-%m}"
    first, last = _month_days(month)
    days = await db.scalar(
        select(func.count(StaffAttendance.work_date.distinct())).where(
            StaffAttendance.role_id.in_(jobs),
            StaffAttendance.came_at.is_not(None),
            StaffAttendance.work_date.between(first, last),
        )
    )
    return PersonAttendance(month=month, days_came=days or 0)
