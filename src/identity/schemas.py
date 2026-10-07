import uuid
from datetime import datetime

from pydantic import BaseModel, Field


class UserResponse(BaseModel):
    id: uuid.UUID
    phone_number: str
    is_active: bool
    created_at: datetime


class StoreResponse(BaseModel):
    id: uuid.UUID
    name: str
    currency_code: str


class RegisterRequest(BaseModel):
    phone_number: str = Field(..., description="Phone number in E.164 format")
    password: str = Field(..., min_length=10, description="Password >= 10 chars")
    store_name: str = Field(..., min_length=1, max_length=255, description="Initial store name")


class LoginRequest(BaseModel):
    phone_number: str
    password: str


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user: UserResponse
    store: StoreResponse


class RefreshTokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class SessionResponse(BaseModel):
    id: uuid.UUID
    created_at: datetime
    expires_at: datetime
    is_current: bool
