import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from src.stores.types import StockPolicy, StoreType


class StoreMembershipSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    store_id: uuid.UUID
    store_name: str
    store_type: StoreType
    stock_policy: StockPolicy
    is_owner: bool
    roles: list[str]
    permissions: list[str]
    membership_status: str
    membership_version: int
    created_at: datetime


class PendingAccessRequestSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    store_name: str
    status: str
    version: int
    requested_at: datetime


class UserProfileResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    firebase_uid: str
    phone_number: str
    display_name: str
    is_active: bool
    created_at: datetime
    updated_at: datetime


class BootstrapRequest(BaseModel):
    display_name: str | None = Field(
        default=None,
        description="User profile display name (1-100 characters, required for new user)",
    )
    store_name: str | None = Field(
        default=None,
        description="Optional/legacy parameter",
    )


class BootstrapResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user: UserProfileResponse
    stores: list[StoreMembershipSummary]
    pending_access_requests: list[PendingAccessRequestSummary] = Field(default_factory=list)
    is_new_user: bool = False
    validated_at: datetime | None = None
    offline_valid_until: datetime | None = None


class MeResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user: UserProfileResponse
    stores: list[StoreMembershipSummary]


class AccountDeletionResponse(BaseModel):
    """Outcome of an account-deletion request.

    Reports the state of this service's records. The Firebase account is deleted
    immediately afterwards on a best-effort basis; a failure there is logged for
    operators rather than surfaced, because once these records are erased the
    caller can no longer authenticate to retry.
    """

    deleted: bool = True
    deleted_at: datetime
    retained_store_ids: list[uuid.UUID] = Field(default_factory=list)
