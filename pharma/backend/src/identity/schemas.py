import re
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

CLIENT_AUTH_ERROR_CODE_RE = re.compile(r"^(?:auth/[a-z0-9-]{1,64}|unknown)\Z")


class SessionPremisesItem(BaseModel):
    id: UUID
    name: str
    slug: str
    role: Literal["owner", "staff"]


class SessionResponse(BaseModel):
    user_id: UUID
    phone_number: str
    premises: list[SessionPremisesItem]


class ClientAuthErrorRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    stage: Literal["send", "resend", "verify"]
    code: str = Field(max_length=69)

    @field_validator("code")
    @classmethod
    def validate_code(cls, value: str) -> str:
        if not CLIENT_AUTH_ERROR_CODE_RE.fullmatch(value):
            raise ValueError("Invalid auth error code")
        return value
