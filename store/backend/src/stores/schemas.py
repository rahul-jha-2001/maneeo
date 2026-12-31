import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from src.stores.types import StockPolicy, StoreType


class StoreDetailResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    currency_code: str
    store_type: StoreType
    stock_policy: StockPolicy
    created_at: datetime


class UpdateStockPolicyRequest(BaseModel):
    # Every store runs on "warn" for now. "allow" and "block" still work at
    # checkout, so turning the choice back on means widening this to StockPolicy.
    stock_policy: Literal["warn"]


class StoreCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=255, description="Store name")
    store_type: StoreType


class StoreCreateResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    currency_code: str
    store_type: StoreType
    join_code: str
    created_at: datetime


class JoinCodeResponse(BaseModel):
    join_code: str


class StoreAccessRequestCreate(BaseModel):
    join_code: str = Field(min_length=1, max_length=10, description="Store join code")


class StoreAccessRequestResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    store_name: str
    status: str
    version: int
    requested_at: datetime


class StoreAccessRequestMineResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    store_name: str
    status: str
    version: int
    requested_at: datetime
    decided_at: datetime | None = None


class StoreAccessRequestAdminResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID
    display_name: str
    phone_number: str
    status: str
    version: int
    requested_at: datetime
    decided_at: datetime | None = None


class ApproveAccessRequest(BaseModel):
    role_codes: list[str] = Field(
        min_length=1,
        description="Non-empty list of predefined staff roles: inventory, cashier",
    )


class MembershipDetailResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID
    display_name: str
    phone_number: str
    membership_type: str
    status: str
    version: int
    roles: list[str]
    permissions: list[str]
    approved_by_user_id: uuid.UUID | None = None
    approved_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class MembershipUpdateRequest(BaseModel):
    role_codes: list[str] | None = Field(
        default=None,
        description="Complete set of staff roles to assign",
    )
    status: Literal["active", "suspended"] | None = Field(
        default=None,
        description="Target membership status",
    )
