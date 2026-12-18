from datetime import date, datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field

LicenceType = Literal["form_20", "form_21", "other"]
RecordStatus = Literal["active", "inactive"]


class LicenceCreate(BaseModel):
    licence_type: LicenceType
    number: str = Field(min_length=1, max_length=128)
    holder_name: str = Field(min_length=1, max_length=255)
    issued_on: date | None = None
    valid_until: date | None = None
    status: RecordStatus = "active"
    document_file_id: UUID | None = None


class LicenceUpdate(BaseModel):
    licence_type: LicenceType | None = None
    number: str | None = Field(default=None, min_length=1, max_length=128)
    holder_name: str | None = Field(default=None, min_length=1, max_length=255)
    issued_on: date | None = None
    valid_until: date | None = None
    status: RecordStatus | None = None
    document_file_id: UUID | None = None


class LicenceResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    premises_id: UUID
    licence_type: str
    number: str
    holder_name: str
    issued_on: date | None
    valid_until: date | None
    status: str
    document_file_id: UUID | None
    created_at: datetime
    updated_at: datetime


class LicenceListResponse(BaseModel):
    items: list[LicenceResponse]
    total: int
    limit: int
    offset: int


class PharmacistCreate(BaseModel):
    name: str = Field(min_length=1, max_length=255)
    registration_number: str = Field(min_length=1, max_length=128)
    council: str = Field(default="UP Pharmacy Council", min_length=1, max_length=255)
    photo_file_id: UUID | None = None
    assigned_from: date | None = None
    assigned_until: date | None = None
    status: RecordStatus = "active"
    publish_consent: bool = False


class PharmacistUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=255)
    registration_number: str | None = Field(default=None, min_length=1, max_length=128)
    council: str | None = Field(default=None, min_length=1, max_length=255)
    photo_file_id: UUID | None = None
    assigned_from: date | None = None
    assigned_until: date | None = None
    status: RecordStatus | None = None
    publish_consent: bool | None = None


class PharmacistResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    premises_id: UUID
    name: str
    registration_number: str
    council: str
    photo_file_id: UUID | None
    assigned_from: date | None
    assigned_until: date | None
    status: str
    publish_consent_at: datetime | None
    created_at: datetime
    updated_at: datetime


class PharmacistListResponse(BaseModel):
    items: list[PharmacistResponse]
    total: int
    limit: int
    offset: int
