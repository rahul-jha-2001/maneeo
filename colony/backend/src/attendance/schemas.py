from datetime import datetime
from uuid import UUID

from pydantic import AwareDatetime

from src.identity.schemas import StaffRole
from src.properties.schemas import PersonRef
from src.shared.schemas import ApiIn, ApiOut, ShortText


class AttendanceIn(ApiIn):
    """What is left out is cleared. With no time and no note the row goes away."""

    came_at: AwareDatetime | None = None
    left_at: AwareDatetime | None = None
    note: ShortText | None = None


class AttendanceRow(ApiOut):
    role_id: UUID
    user_id: UUID
    name: str
    role: StaffRole
    came_at: datetime | None
    left_at: datetime | None
    note: str | None
    marked_by: PersonRef | None


class AttendanceTotal(ApiOut):
    role_id: UUID
    user_id: UUID
    name: str
    role: StaffRole
    days_came: int
    minutes: int  # over the days that have both times


class PersonAttendance(ApiOut):
    month: str
    days_came: int
