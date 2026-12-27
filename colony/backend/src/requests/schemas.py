from datetime import date, datetime
from typing import Literal
from uuid import UUID

from pydantic import Field

from src.shared.schemas import ApiIn, ApiOut, LongText, Name, PhotoLink, ShortText

RequestStatus = Literal["queued", "assigned", "visited", "waiting", "done", "closed", "cancelled"]
WaitingFor = Literal["part", "resident", "vendor", "approval"]
Priority = Literal["normal", "urgent"]


class CategoryIn(ApiIn):
    name: Name
    target_hours: int = Field(default=48, ge=1, le=2160)


class CategoryPatch(ApiIn):
    name: Name | None = None
    target_hours: int | None = Field(default=None, ge=1, le=2160)
    is_active: bool | None = None


class CategoryOut(ApiOut):
    id: UUID
    name: str
    target_hours: int
    is_active: bool


class WorkerOut(ApiOut):
    role_id: UUID
    user_id: UUID
    name: str
    category_ids: list[UUID]
    open_jobs: int


class WorkerCategoriesIn(ApiIn):
    category_ids: list[UUID]


class RequestIn(ApiIn):
    id: UUID  # made on the phone; sending it again returns the saved request
    flat_id: UUID | None = None
    location_note: ShortText | None = None  # required when flat_id is null
    category_id: UUID
    title: ShortText
    description: LongText | None = None
    priority: Priority = "normal"
    photo_ids: list[UUID] = Field(default=[], max_length=5)


class AssignIn(ApiIn):
    version: int
    role_id: UUID
    note: LongText | None = None


class StatusIn(ApiIn):
    version: int
    status: Literal["visited", "waiting", "done", "closed", "cancelled"]
    waiting_for: WaitingFor | None = None  # required for, and only for, waiting
    expected_on: date | None = None
    note: LongText | None = None
    photo_ids: list[UUID] = Field(default=[], max_length=5)


class ReopenIn(ApiIn):
    version: int
    note: LongText


class CommentIn(ApiIn):
    note: LongText
    is_internal: bool = False  # office only
    photo_ids: list[UUID] = Field(default=[], max_length=5)


class RatingIn(ApiIn):
    rating: int = Field(ge=1, le=5)


class RequestSummary(ApiOut):
    id: UUID
    number: int
    title: str
    category: str
    place: str  # "B-203" or the location note
    priority: Priority
    status: RequestStatus
    waiting_for: WaitingFor | None
    expected_on: date | None
    worker_name: str | None
    worker_user_id: UUID | None
    flat_id: UUID | None
    due_at: datetime
    is_overdue: bool  # past due and not done, closed or cancelled
    created_at: datetime
    version: int


class TimelineItem(ApiOut):
    id: UUID
    kind: Literal["created", "assigned", "status", "comment", "reopened", "rated"]
    at: datetime
    by: str  # person's name, or "System"
    by_user_id: UUID | None
    from_status: RequestStatus | None
    to_status: RequestStatus | None
    worker_name: str | None
    worker_user_id: UUID | None
    note: str | None
    is_internal: bool
    photos: list[PhotoLink]


class RequestAllowed(ApiOut):
    """What this person can do now, so the apps never repeat the rules."""

    assign: bool
    statuses: list[RequestStatus]
    reopen: bool
    rate: bool
    comment_internally: bool


class RequestDetail(RequestSummary):
    category_id: UUID
    assigned_to_role_id: UUID | None
    raised_by: str
    raised_by_user_id: UUID
    description: str | None
    rating: int | None
    closes_at: datetime | None  # when a done request closes by itself
    timeline: list[TimelineItem]
    allowed: RequestAllowed


class RequestCounts(ApiOut):
    queued: int
    in_progress: int  # assigned, visited or waiting
    overdue: int
    done: int  # waiting for the resident to confirm
