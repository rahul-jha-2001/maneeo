from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import AwareDatetime, Field, StringConstraints

from src.identity.schemas import HelpRelation
from src.shared.schemas import ApiIn, ApiOut, Name, PhoneInput, PhotoLink, ShortText

VisitKind = Literal["guest", "delivery", "cab", "service", "daily_help"]
VisitStatus = Literal["waiting", "expired", "approved", "refused", "turned_away", "inside", "left"]
Decision = Literal["pending", "approved", "refused", "no_response"]
DecidedVia = Literal["app", "phone_call", "pass", "daily_help"]
Check = Literal["confirmed", "disputed"]
EventKind = Literal[
    "arrived",
    "approved",
    "refused",
    "no_response",
    "asked_again",
    "turned_away",
    "entered",
    "left",
    "corrected",
    "confirmed",
    "disputed",
    "purged",
]


# ---- Set-up by the office ----
class GateIn(ApiIn):
    name: Name


class GateOut(ApiOut):
    id: UUID
    name: str
    is_active: bool


# ---- Gate entry desk ----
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


class ShiftIn(ApiIn):
    id: UUID
    gate_id: UUID


class ShiftOut(ApiOut):
    id: UUID
    gate_id: UUID
    gate_name: str
    user_id: UUID
    guard_name: str
    started_at: datetime
    ended_at: datetime | None


class GateDesk(ApiOut):
    """What the gate screen loads on open. No resident numbers or pass codes."""

    server_time: datetime
    shift: ShiftOut | None
    gates: list[GateOut]
    flats: list[GateFlat]


class CodeIn(ApiIn):
    code: Annotated[
        str, StringConstraints(strip_whitespace=True, pattern=r"^(?:[0-9]{4}|[0-9]{6})$")
    ]


class GateCodeOut(ApiOut):
    visitor_pass: GatePass | None = Field(default=None, serialization_alias="pass")
    daily_help: GateHelp | None = None


class KnownVisitorOut(ApiOut):
    visitor_name: str | None
    company: str | None
    vehicle_number: str | None


class NewVisit(ApiIn):
    id: UUID
    kind: VisitKind
    flat_ids: list[UUID] = Field(min_length=1, max_length=20)
    visitor_name: Name | None = None
    visitor_phone: PhoneInput | None = None
    vehicle_number: Annotated[str, StringConstraints(max_length=20)] | None = None
    company: Name | None = None
    party_size: int = Field(default=1, ge=1, le=50)
    pass_id: UUID | None = None
    gate_code_id: UUID | None = None
    photo_id: UUID | None = None


class PhoneAnswerIn(ApiIn):
    flat_id: UUID
    decision: Literal["approved", "refused"]


class CallNumberIn(ApiIn):
    flat_id: UUID


class CallNumber(ApiOut):
    name: str
    phone: str


# ---- Visits, as seen by the gate, residents and the office ----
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
    asked_at: datetime
    expires_at: datetime
    entered_at: datetime | None
    left_at: datetime | None
    call_from: datetime | None  # when the guard may phone, or null once not waiting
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
    "phone_approval",
    "disputed",
    "still_inside",  # entered over 12 hours ago
    "corrected",
]


class RegisterRow(VisitOut):
    guard_name: str | None
    guard_user_id: UUID | None
    details_removed: bool
    flags: list[RegisterFlag]


class RegisterEvent(ApiOut):
    kind: EventKind
    flat_label: str | None
    by: str  # guard's or resident's name, or "System"
    by_user_id: UUID | None
    occurred_at: datetime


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


class GateToday(ApiOut):
    entries_today: int
    inside_now: int
    waiting_now: int
    flagged_today: int
