from datetime import date, datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


class PriceListCreate(BaseModel):
    manufacturer: str = Field(min_length=1, max_length=255)
    title: str = Field(min_length=1, max_length=255)
    version_label: str | None = Field(default=None, max_length=128)
    effective_from: date | None = None
    file_id: UUID
    is_public: bool = True


class PriceListUpdate(BaseModel):
    manufacturer: str | None = Field(default=None, min_length=1, max_length=255)
    title: str | None = Field(default=None, min_length=1, max_length=255)
    version_label: str | None = Field(default=None, max_length=128)
    effective_from: date | None = None
    file_id: UUID | None = None
    is_public: bool | None = None


class PriceListResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    premises_id: UUID
    manufacturer: str
    title: str
    version_label: str | None
    effective_from: date | None
    file_id: UUID
    is_public: bool
    created_at: datetime
    updated_at: datetime


class PriceListListResponse(BaseModel):
    items: list[PriceListResponse]
    total: int
    limit: int
    offset: int
