from typing import Literal
from uuid import UUID

from pydantic import BaseModel


class SessionPremisesItem(BaseModel):
    id: UUID
    name: str
    slug: str
    role: Literal["owner", "staff"]


class SessionResponse(BaseModel):
    user_id: UUID
    phone_number: str
    premises: list[SessionPremisesItem]
