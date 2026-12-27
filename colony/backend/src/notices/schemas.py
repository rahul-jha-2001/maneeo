from uuid import UUID

from pydantic import AwareDatetime, Field

from src.shared.schemas import ApiIn, ApiOut, LongText, PhotoLink, ShortText


class NoticeIn(ApiIn):
    id: UUID  # made by the sender; sending it again returns the saved notice
    title: ShortText
    body: LongText
    is_urgent: bool = False
    block_ids: list[UUID] = Field(default=[], max_length=200)  # empty: the whole society
    expires_at: AwareDatetime | None = None
    photo_ids: list[UUID] = Field(default=[], max_length=5)


class NoticeOut(ApiOut):
    id: UUID
    title: str
    body: str
    is_urgent: bool
    posted_by: str
    blocks: list[str]  # empty: the whole society
    published_at: AwareDatetime
    expires_at: AwareDatetime | None
    withdrawn_at: AwareDatetime | None
    is_read: bool
    can_manage: bool
    photos: list[PhotoLink]


class NotRead(ApiOut):
    user_id: UUID
    name: str
    flat: str
    has_joined: bool  # false: has never logged in to the app


class NoticeReaders(ApiOut):
    """Residents only. Someone with two flats counts once for each."""

    total: int
    read: int
    not_read: list[NotRead]
