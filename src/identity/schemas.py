import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class StoreMembershipSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    store_id: uuid.UUID
    store_name: str
    role: str
    created_at: datetime


class UserProfileResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    firebase_uid: str
    phone_number: str
    is_active: bool
    created_at: datetime
    updated_at: datetime


class BootstrapRequest(BaseModel):
    store_name: str | None = Field(
        default=None,
        description="Initial store name for a new user (required for new user)",
    )


class BootstrapResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user: UserProfileResponse
    stores: list[StoreMembershipSummary]
    is_new_user: bool = False


class MeResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user: UserProfileResponse
    stores: list[StoreMembershipSummary]
