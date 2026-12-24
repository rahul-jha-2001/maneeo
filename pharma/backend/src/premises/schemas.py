import re
from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

Jurisdiction = Literal["IN-UP"]
PharmacyType = Literal["retail", "hospital"]
MemberRole = Literal["owner", "staff"]
MemberStatus = Literal["invited", "active", "revoked"]

PINCODE_RE = re.compile(r"[1-9][0-9]{5}")


def _validate_pincode(value: object) -> object:
    if value is None or not isinstance(value, str):
        return value
    trimmed = value.strip()
    if not trimmed:
        return None
    if not PINCODE_RE.fullmatch(trimmed):
        raise ValueError("PIN code must be 6 digits and cannot start with 0")
    return trimmed


class PremisesCreate(BaseModel):
    name: str = Field(min_length=1, max_length=255)
    owner_name: str = Field(min_length=2, max_length=255)
    slug: str | None = Field(default=None, max_length=64)
    address_line1: str | None = Field(default=None, max_length=255)
    address_line2: str | None = Field(default=None, max_length=255)
    city: str | None = Field(default=None, max_length=128)
    pincode: str | None = Field(default=None, max_length=16)
    district: str | None = Field(default=None, max_length=128)
    jurisdiction: Jurisdiction = "IN-UP"
    pharmacy_type: PharmacyType = "retail"
    contact_phone: str | None = Field(default=None, max_length=32)
    contact_email: str | None = Field(default=None, max_length=255)

    @field_validator("owner_name", mode="before")
    @classmethod
    def _strip_owner_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("pincode", mode="before")
    @classmethod
    def _validate_pincode(cls, value: object) -> object:
        return _validate_pincode(value)


class PremisesUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=255)
    owner_name: str | None = Field(default=None, min_length=2, max_length=255)
    slug: str | None = Field(default=None, max_length=64)
    address_line1: str | None = Field(default=None, max_length=255)
    address_line2: str | None = Field(default=None, max_length=255)
    city: str | None = Field(default=None, max_length=128)
    pincode: str | None = Field(default=None, max_length=16)
    district: str | None = Field(default=None, max_length=128)
    pharmacy_type: PharmacyType | None = None
    contact_phone: str | None = Field(default=None, max_length=32)
    contact_email: str | None = Field(default=None, max_length=255)

    @field_validator("owner_name", mode="before")
    @classmethod
    def _validate_owner_name(cls, value: object) -> object:
        if value is None:
            raise ValueError("Owner name cannot be blank")
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("pincode", mode="before")
    @classmethod
    def _validate_pincode(cls, value: object) -> object:
        return _validate_pincode(value)


class PremisesResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    slug: str
    name: str
    owner_name: str | None
    address_line1: str | None
    address_line2: str | None
    city: str | None
    pincode: str | None
    district: str | None
    jurisdiction: str
    pharmacy_type: str
    contact_phone: str | None
    contact_email: str | None
    current_publication_id: UUID | None
    stock_verified_at: datetime | None
    last_publish_error: str | None
    name_publish_pending: bool
    link_changed_at: datetime | None
    link_notice_dismissed_at: datetime | None
    link_notice_pending: bool
    suspended_at: datetime | None
    suspended_reason: str | None
    closed_at: datetime | None
    created_at: datetime
    updated_at: datetime


class MemberInviteRequest(BaseModel):
    phone: str = Field(min_length=1, max_length=32)
    role: Literal["staff"] = "staff"


class MemberResponse(BaseModel):
    id: UUID
    user_id: UUID | None
    phone_number: str | None
    invited_phone: str | None
    role: str
    status: str
    created_at: datetime


class MemberListResponse(BaseModel):
    items: list[MemberResponse]
    total: int


class ClosePremisesRequest(BaseModel):
    confirm_slug: str = Field(min_length=1, max_length=64)


class ClosePremisesResponse(BaseModel):
    closed_at: datetime
