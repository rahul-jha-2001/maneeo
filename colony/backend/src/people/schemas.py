from datetime import date, datetime
from typing import Literal
from uuid import UUID

from src.attendance.schemas import PersonAttendance
from src.identity.schemas import Relation, StaffRole
from src.requests.schemas import RequestStatus
from src.shared.schemas import ApiIn, ApiOut, Name, PhoneInput


class PersonHome(ApiOut):
    flat_user_id: UUID
    flat_id: UUID
    label: str
    relation: Relation
    lives_here: bool
    pays_bills: bool
    starts_on: date
    ends_on: date | None  # set when it is over


class PersonRole(ApiOut):
    role_id: UUID
    role: StaffRole
    block: str | None
    starts_on: date
    ends_on: date | None


class PersonGateCode(ApiOut):
    id: UUID
    code: str
    is_active: bool


class PersonRequest(ApiOut):
    id: UUID
    number: int
    title: str
    status: RequestStatus
    part: Literal["raised", "assigned"]
    created_at: datetime


class PersonOut(ApiOut):
    """One person in one society. Everyone there may see the name and the jobs; the rest is
    filled in only as far as the viewer may see it."""

    id: UUID
    name: str
    phone: str | None
    has_joined: bool
    can_edit: bool
    flats: list[PersonHome]
    roles: list[PersonRole]
    gate_code: PersonGateCode | None
    requests: list[PersonRequest]  # newest first
    # This month. For the person and whoever manages staff; null without a job.
    attendance: PersonAttendance | None


class PersonPatch(ApiIn):
    name: Name | None = None
    phone: PhoneInput | None = None
