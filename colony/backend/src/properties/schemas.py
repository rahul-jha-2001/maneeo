from datetime import date
from typing import Annotated, Literal
from uuid import UUID

from pydantic import Field, StringConstraints

from src.identity.schemas import OrgRole, Relation, StaffRole
from src.shared.schemas import ApiIn, ApiOut, Name, PhoneInput, ShortText

FlatNumber = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=20)]
Pin = Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")]
Pincode = Annotated[str, StringConstraints(pattern=r"^[1-9][0-9]{5}$")]
InviteStatus = Literal["invited", "active", "removed"]


class SocietyIn(ApiIn):
    name: Name
    address: ShortText | None = None
    city: Name | None = None
    state: Name | None = None
    pincode: Pincode | None = None


class SocietyPatch(ApiIn):
    name: Name | None = None
    address: ShortText | None = None
    city: Name | None = None
    state: Name | None = None
    pincode: Pincode | None = None
    visitor_response_seconds: int | None = Field(default=None, ge=20, le=300)
    visitor_photo_required: bool | None = None
    gate_retention_days: int | None = Field(default=None, ge=7, le=365)
    request_auto_close_days: int | None = Field(default=None, ge=1, le=30)


class SocietyOut(ApiOut):
    id: UUID
    organization_id: UUID | None
    name: str
    address: str | None
    city: str | None
    state: str | None
    pincode: str | None
    visitor_response_seconds: int
    visitor_photo_required: bool
    gate_retention_days: int
    request_auto_close_days: int


class HandoverIn(ApiIn):
    admin_phone: PhoneInput  # must already have an account
    admin_name: Name
    confirm_name: str  # the property's name, typed by the owner


class OrgMemberIn(ApiIn):
    phone: PhoneInput
    role: OrgRole


class OrgMemberOut(ApiOut):
    id: UUID
    phone: str
    role: OrgRole
    status: InviteStatus


class BlockIn(ApiIn):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=40)]
    sort_order: int = 0


class BlockOut(ApiOut):
    id: UUID
    name: str
    sort_order: int


class FlatIn(ApiIn):
    block_id: UUID
    number: FlatNumber
    floor: int | None = Field(default=None, ge=-5, le=200)
    area_sqft: int | None = Field(default=None, gt=0, le=100_000)
    flat_type: Name | None = None


class FlatPatch(ApiIn):
    number: FlatNumber | None = None
    floor: int | None = Field(default=None, ge=-5, le=200)
    area_sqft: int | None = Field(default=None, gt=0, le=100_000)
    flat_type: Name | None = None
    is_active: bool | None = None


class FlatOut(ApiOut):
    id: UUID
    block_id: UUID
    label: str  # "B-203"
    number: str
    floor: int | None
    area_sqft: int | None
    flat_type: str | None
    is_active: bool
    resident_names: list[str]  # invited or active people who live there


class OccupancyIn(ApiIn):
    """Office adds anyone. A resident who lives in the flat may add family only."""

    flat_id: UUID
    name: Name
    phone: PhoneInput
    relation: Relation
    lives_here: bool = True
    approves_visitors: bool = True
    sees_bills: bool = True
    starts_on: date | None = None  # default: today in the society


class OccupancyPatch(ApiIn):
    name: Name | None = None
    lives_here: bool | None = None
    approves_visitors: bool | None = None
    sees_bills: bool | None = None


class OccupancyEnd(ApiIn):
    ends_on: date | None = None  # default and latest: today; access stops at once


class OccupancyOut(ApiOut):
    id: UUID
    flat_id: UUID
    name: str
    phone: str | None
    relation: Relation
    lives_here: bool
    approves_visitors: bool
    sees_bills: bool
    status: Literal["invited", "active", "ended"]
    starts_on: date
    ends_on: date | None


class VehicleIn(ApiIn):
    flat_id: UUID
    number: Annotated[str, StringConstraints(strip_whitespace=True, min_length=4, max_length=20)]
    kind: Literal["two_wheeler", "car", "other"]


class VehicleOut(ApiOut):
    id: UUID
    flat_id: UUID
    number: str
    kind: Literal["two_wheeler", "car", "other"]


class FlatDetail(FlatOut):
    people: list[OccupancyOut]  # ended ones only for the office
    vehicles: list[VehicleOut]


class MembershipIn(ApiIn):
    name: Name
    phone: PhoneInput | None = None  # required unless role is guard
    role: StaffRole
    block_id: UUID | None = None  # required for, and only for, secretary
    pin: Pin | None = None  # required for, and only for, guard


class MembershipOut(ApiOut):
    id: UUID
    name: str
    phone: str | None
    role: StaffRole
    block_id: UUID | None
    status: InviteStatus


class PinIn(ApiIn):
    pin: Pin


class ImportRow(ApiOut):
    row: int  # row number in the sheet
    block: str
    flat: str
    floor: int | None = None
    area_sqft: int | None = None
    owner_name: str | None = None
    owner_phone: str | None = None
    tenant_name: str | None = None
    tenant_phone: str | None = None


class ImportProblem(ApiOut):
    row: int
    column: str | None
    message: str


class ImportPreview(ApiOut):
    rows: list[ImportRow]
    problems: list[ImportProblem]
    new_blocks: int
    new_flats: int
    new_people: int


class ImportResult(ApiOut):
    blocks_created: int
    flats_created: int
    people_invited: int
