from datetime import date
from typing import Annotated, Literal, Self
from uuid import UUID

from pydantic import Field, StringConstraints

from src.identity.models import User
from src.identity.schemas import HomeRelation, Relation, StaffRole
from src.properties.models import FlatUser, SocietyRole
from src.shared.schemas import ApiIn, ApiOut, Name, PhoneInput, ShortText

FlatNumber = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=20)]
Pin = Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")]
Pincode = Annotated[str, StringConstraints(pattern=r"^[1-9][0-9]{5}$")]


class PersonRef(ApiOut):
    """Someone named on a screen. ``id`` opens their own page."""

    id: UUID
    name: str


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
    gate_retention_days: int | None = Field(default=None, ge=7, le=365)
    request_auto_close_days: int | None = Field(default=None, ge=1, le=30)


class SocietyOut(ApiOut):
    id: UUID
    name: str
    address: str | None
    city: str | None
    state: str | None
    pincode: str | None
    visitor_response_seconds: int
    gate_retention_days: int
    request_auto_close_days: int


class BlockIn(ApiIn):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=40)]
    sort_order: int = 0


class BlockOut(ApiOut):
    id: UUID
    name: str
    sort_order: int


class FlatIn(ApiIn):
    block_id: UUID | None = None  # none in a society without blocks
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
    block_id: UUID | None
    label: str  # "B-203", or "203" without a block
    number: str
    floor: int | None
    area_sqft: int | None
    flat_type: str | None
    is_active: bool
    residents: list[PersonRef]  # people who live there


def _with_person(link: FlatUser | SocietyRole, person: User) -> dict[str, object]:
    return {
        **{column.key: getattr(link, column.key) for column in link.__table__.columns},
        "name": person.display_name,
        "phone": person.phone,
        "has_joined": person.has_joined,
    }


class FlatUserIn(ApiIn):
    """Office adds anyone. A resident who lives in the flat may add family only."""

    flat_id: UUID
    name: Name
    phone: PhoneInput
    relation: HomeRelation
    lives_here: bool = True
    approves_visitors: bool = True
    sees_bills: bool = True
    pays_bills: bool | None = None  # default: owners and tenants who see the bills
    starts_on: date | None = None  # default: today in the society


class FlatUserPatch(ApiIn):
    lives_here: bool | None = None
    approves_visitors: bool | None = None
    sees_bills: bool | None = None
    pays_bills: bool | None = None


class FlatUserEnd(ApiIn):
    ends_on: date | None = None  # default and latest: today; access stops at once


class FlatUserOut(ApiOut):
    id: UUID
    flat_id: UUID
    user_id: UUID
    name: str
    phone: str | None
    has_joined: bool  # has logged in to the app
    relation: Relation
    lives_here: bool
    approves_visitors: bool
    sees_bills: bool
    pays_bills: bool
    status: Literal["active", "ended"]
    starts_on: date
    ends_on: date | None

    @classmethod
    def of(cls, flat_user: FlatUser, person: User) -> Self:
        return cls.model_validate(_with_person(flat_user, person))


class VehicleIn(ApiIn):
    flat_id: UUID
    number: Annotated[str, StringConstraints(strip_whitespace=True, min_length=4, max_length=20)]
    kind: Literal["two_wheeler", "car", "other"]


class VehicleOut(ApiOut):
    id: UUID
    flat_id: UUID
    number: str
    kind: Literal["two_wheeler", "car", "other"]


SlotKind = Literal["car", "two_wheeler", "any"]
SlotNumber = Annotated[
    str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=20)
]


class ParkingSlotIn(ApiIn):
    number: SlotNumber
    kind: SlotKind
    flat_id: UUID | None = None


class ParkingSlotPatch(ApiIn):
    number: SlotNumber | None = None
    kind: SlotKind | None = None
    flat_id: UUID | None = None  # sent as null: the slot is free again
    is_active: bool | None = None


class SlotFlat(ApiOut):
    id: UUID
    label: str


class ParkingSlotOut(ApiOut):
    id: UUID
    number: str
    kind: SlotKind
    is_active: bool
    flat: SlotFlat | None


class FlatDetail(FlatOut):
    people: list[FlatUserOut]  # home and household help; ended ones only for the office
    vehicles: list[VehicleOut]
    parking: list[ParkingSlotOut]


class SocietyRoleIn(ApiIn):
    name: Name
    phone: PhoneInput | None = None  # required unless role is guard
    role: StaffRole
    block_id: UUID | None = None  # required for, and only for, secretary
    pin: Pin | None = None  # required for, and only for, guard


class SocietyRoleOut(ApiOut):
    id: UUID
    user_id: UUID
    name: str
    phone: str | None
    has_joined: bool
    role: StaffRole
    block_id: UUID | None

    @classmethod
    def of(cls, society_role: SocietyRole, person: User) -> Self:
        return cls.model_validate(_with_person(society_role, person))


class PinIn(ApiIn):
    pin: Pin


class ImportRow(ApiOut):
    row: int  # row number in the sheet
    block: str  # "" when the society has no blocks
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
    people_added: int
