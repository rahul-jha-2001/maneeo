from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import AwareDatetime, Field, StringConstraints

from src.identity.schemas import HelpRelation
from src.shared.schemas import ApiIn, ApiOut, Name, PhoneInput, PhotoLink, ShortText

VisitKind = Literal["guest", "delivery", "cab", "service", "daily_help"]
VisitStatus = Literal["waiting", "approved", "refused", "inside", "left"]
Decision = Literal["pending", "approved", "refused", "no_response"]
DecidedVia = Literal["app", "phone_call", "pass", "daily_help"]
Check = Literal["confirmed", "disputed"]
EventKind = Literal[
    "arrived",
    "approved",
    "refused",
    "no_response",
    "entered",
    "left",
    "corrected",
    "confirmed",
    "disputed",
    "purged",
]
Pin = Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")]


# ---- Set-up by the office ----
class GateIn(ApiIn):
    name: Name


class GateOut(ApiOut):
    id: UUID
    name: str
    is_active: bool


class GateDeviceIn(ApiIn):
    gate_id: UUID
    label: Name


class GateDeviceOut(ApiOut):
    id: UUID
    gate_id: UUID
    label: str
    state: Literal["waiting", "active", "revoked"]
    last_seen_at: datetime | None


class GateDeviceCreated(GateDeviceOut):
    enrol_code: str  # shown once, as a QR code; works once, for 15 minutes
    enrol_expires_at: datetime


# ---- The gate phone (header X-Gate-Token) ----
class EnrolIn(ApiIn):
    enrol_code: str = Field(max_length=100)


class EnrolOut(ApiOut):
    token: str
    device_id: UUID
    gate_id: UUID
    gate_name: str
    society_id: UUID
    society_name: str


class GateGuard(ApiOut):
    role_id: UUID
    name: str


class GateFlat(ApiOut):
    id: UUID
    label: str
    resident_names: list[str]
    can_ask_in_app: bool  # someone who approves visitors has logged in


class GatePass(ApiOut):
    id: UUID
    code: str
    flat_id: UUID
    visitor_name: str | None
    valid_from: datetime
    valid_until: datetime
    entries_left: int


class GateHelp(ApiOut):
    id: UUID
    code: str
    name: str
    relations: list[HelpRelation]
    flat_ids: list[UUID]
    photo: PhotoLink | None


class GateData(ApiOut):
    """Everything the phone keeps so it can work without internet. No resident numbers."""

    server_time: datetime
    visitor_response_seconds: int
    last_device_seq: int  # highest saved event number for this phone
    guards: list[GateGuard]
    flats: list[GateFlat]
    passes: list[GatePass]  # usable now or in the next 48 hours
    daily_help: list[GateHelp]


class ShiftIn(ApiIn):
    id: UUID
    role_id: UUID
    pin: Pin | None = None  # null only when the shift began offline
    started_at: AwareDatetime


class ShiftEnd(ApiIn):
    ended_at: AwareDatetime


class ShiftOut(ApiOut):
    id: UUID
    role_id: UUID
    guard_name: str
    pin_verified: bool
    started_at: datetime
    ended_at: datetime | None


class NewVisit(ApiIn):
    kind: VisitKind
    flat_ids: list[UUID] = Field(min_length=1, max_length=20)
    visitor_name: Name | None = None
    visitor_phone: PhoneInput | None = None
    vehicle_number: Annotated[str, StringConstraints(max_length=20)] | None = None
    company: Name | None = None
    party_size: int = Field(default=1, ge=1, le=50)
    pass_id: UUID | None = None
    gate_code_id: UUID | None = None
    offline: bool = False


class GateEventIn(ApiIn):
    id: UUID
    device_seq: int = Field(ge=1)
    shift_id: UUID
    visit_id: UUID
    kind: Literal["arrived", "approved", "refused", "no_response", "entered", "left"]
    occurred_at: AwareDatetime
    flat_id: UUID | None = None  # required for approved, refused and no_response
    decided_via: Literal["phone_call"] | None = None  # required for approved and refused
    visit: NewVisit | None = None  # required for, and only for, arrived


class SyncIn(ApiIn):
    events: list[GateEventIn] = Field(min_length=1, max_length=100)


class SyncResult(ApiOut):
    id: UUID
    status: Literal["saved", "already_saved", "rejected"]
    code: str | None = None


class SyncOut(ApiOut):
    results: list[SyncResult]


class CallNumberIn(ApiIn):
    shift_id: UUID
    visit_id: UUID
    flat_id: UUID


class CallNumber(ApiOut):
    name: str
    phone: str


# ---- Visits, as seen by the gate phone, residents and the office ----
class VisitFlat(ApiOut):
    flat_id: UUID
    label: str
    decision: Decision
    decided_via: DecidedVia | None
    decided_by: str | None
    decided_by_user_id: UUID | None
    decided_at: datetime | None
    resident_check: Check | None


class VisitOut(ApiOut):
    id: UUID
    kind: VisitKind
    status: VisitStatus
    visitor_name: str | None
    vehicle_number: str | None
    company: str | None
    party_size: int
    photo: PhotoLink | None
    gate_name: str
    arrived_at: datetime
    entered_at: datetime | None
    left_at: datetime | None
    answer_by: datetime | None  # while waiting: when the guard stops waiting for the app
    flats: list[VisitFlat]  # a resident sees only their own flats


class DecisionIn(ApiIn):
    flat_id: UUID
    decision: Literal["approved", "refused"]


class CheckIn(ApiIn):
    flat_id: UUID
    check: Check


class PassIn(ApiIn):
    id: UUID
    flat_id: UUID
    visitor_name: Name | None = None
    valid_from: AwareDatetime
    valid_until: AwareDatetime  # at most 30 days after valid_from
    max_entries: int = Field(default=1, ge=1, le=50)


class PassOut(ApiOut):
    id: UUID
    flat_id: UUID
    visitor_name: str | None
    code: str
    valid_from: datetime
    valid_until: datetime
    max_entries: int
    used_entries: int
    status: Literal["active", "cancelled", "finished", "expired"]


class FlatRef(ApiOut):
    id: UUID
    label: str


class DailyHelpIn(ApiIn):
    name: Name
    phone: PhoneInput | None = None
    relation: HelpRelation
    flat_ids: list[UUID] = Field(min_length=1, max_length=100)
    photo_id: UUID | None = None  # uploaded with purpose daily_help


class DailyHelpPatch(ApiIn):
    """Their name and phone number are on the person's own page."""

    relation: HelpRelation | None = None
    flat_ids: list[UUID] | None = Field(default=None, max_length=100)
    is_active: bool | None = None
    photo_id: UUID | None = None  # null takes the photo away


class DailyHelpOut(ApiOut):
    id: UUID  # of their gate code
    user_id: UUID
    name: str
    relations: list[HelpRelation]  # maid in one flat, cook in another
    code: str | None  # office only
    phone: str | None  # office only
    is_active: bool
    flats: list[FlatRef]  # a resident sees only their own flats
    photo: PhotoLink | None
    inside_since: datetime | None


# ---- The office's register ----
RegisterFlag = Literal[
    "recorded_offline",
    "phone_approval",
    "pin_not_verified",
    "disputed",
    "still_inside",  # entered over 12 hours ago
    "late_upload",  # reached the server over 10 minutes after it happened
    "pass_problem",  # used offline when the pass was no longer valid
    "corrected",
]


class RegisterRow(VisitOut):
    guard_name: str | None
    guard_user_id: UUID | None
    received_at: datetime
    details_removed: bool
    flags: list[RegisterFlag]


class RegisterEvent(ApiOut):
    kind: EventKind
    flat_label: str | None
    by: str  # guard's or resident's name, or "System"
    by_user_id: UUID | None
    occurred_at: datetime
    received_at: datetime
    device_seq: int | None


class CorrectionIn(ApiIn):
    field: Literal[
        "visitor_name", "visitor_phone", "vehicle_number", "company", "party_size", "left_at"
    ]
    new_value: ShortText
    reason: ShortText


class CorrectionOut(ApiOut):
    field: str
    new_value: str | None
    reason: str
    by: str
    by_user_id: UUID | None
    created_at: datetime


class RegisterDetail(RegisterRow):
    visitor_phone: str | None
    events: list[RegisterEvent]
    corrections: list[CorrectionOut]


class DeviceGap(ApiOut):
    device_id: UUID
    device_label: str
    first_missing: int
    last_missing: int
    after: datetime | None  # when the event before the gap happened
    until: datetime  # when the event after the gap happened


class GateToday(ApiOut):
    entries_today: int
    inside_now: int
    waiting_now: int
    flagged_today: int
