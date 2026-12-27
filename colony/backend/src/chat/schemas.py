from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import Field

from src.shared.schemas import ApiIn, ApiOut, LongText, PhotoLink, ShortText

ChannelKind = Literal["society", "block", "secretaries", "staff"]
WhoCanPost = Literal["everyone", "moderators"]


class ChannelOut(ApiOut):
    id: UUID
    kind: ChannelKind
    block: str | None
    who_can_post: WhoCanPost
    can_post: bool  # false while silenced, or when only moderators may post
    silenced_until: datetime | None
    is_moderator: bool
    is_muted: bool
    unread: int
    last_text: str | None
    last_sender: str | None
    last_at: datetime | None


class ReplyTo(ApiOut):
    id: UUID
    sender: str
    text: str | None  # null: a photo, or removed


class MessageOut(ApiOut):
    id: UUID
    seq: int
    sender_id: UUID
    sender: str
    sender_is_office: bool
    is_mine: bool
    body: str | None
    photo: PhotoLink | None
    reply_to: ReplyTo | None
    request_number: int | None
    is_removed: bool
    is_hidden: bool  # from someone I blocked; the words are left out
    created_at: datetime


class MessagePage(ApiOut):
    """Oldest first. Pass ``older`` back as ``before`` for the messages above."""

    items: list[MessageOut]
    older: int | None


class MessageIn(ApiIn):
    id: UUID  # made on the phone; sending it again returns the saved message
    body: LongText | None = None
    photo_id: UUID | None = None
    reply_to_id: UUID | None = None


class ReadIn(ApiIn):
    seq: int = Field(ge=0)


class MuteIn(ApiIn):
    is_muted: bool


class ChannelPatch(ApiIn):
    who_can_post: WhoCanPost


class SilenceIn(ApiIn):
    hours: int = Field(ge=0, le=720)  # 0 lets them post again


class ReportIn(ApiIn):
    reason: ShortText


class RequestLinkIn(ApiIn):
    request_id: UUID


class BlockIn(ApiIn):
    user_id: UUID


class BlockedUser(ApiOut):
    user_id: UUID
    name: str


class ReportOut(ApiOut):
    """One reported message with everything said about it."""

    message_id: UUID
    channel_id: UUID
    kind: ChannelKind
    block: str | None
    sender_id: UUID
    sender: str
    body: str | None
    photo: PhotoLink | None
    sent_at: datetime
    reasons: list[str]


class ResolveIn(ApiIn):
    resolution: Literal["removed", "kept"]
