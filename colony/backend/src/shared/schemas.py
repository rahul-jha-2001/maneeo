from datetime import datetime
from typing import Annotated, Generic, TypeVar
from uuid import UUID

from pydantic import BaseModel, ConfigDict, StringConstraints

T = TypeVar("T")

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
ShortText = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
LongText = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=4000)]
PhoneInput = Annotated[str, StringConstraints(strip_whitespace=True, min_length=10, max_length=20)]


class ApiIn(BaseModel):
    model_config = ConfigDict(extra="forbid")


class ApiOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class Page(ApiOut, Generic[T]):  # noqa: UP046
    """Newest first. Pass ``next_before`` back as ``before`` for the following page."""

    items: list[T]
    next_before: datetime | None = None


class PhotoLink(ApiOut):
    id: UUID
    url: str
