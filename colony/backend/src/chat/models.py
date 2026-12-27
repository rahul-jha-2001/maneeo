import uuid
from datetime import datetime

from sqlalchemy import BigInteger, CheckConstraint, ForeignKey, Index, UniqueConstraint, text
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import (
    Base,
    CreatedMixin,
    UUIDPrimaryKeyMixin,
    in_society,
    one_of,
    utc_now,
)


class ChatChannel(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """A group. Who is in it follows from flats and roles (see ``members``), never a list."""

    __tablename__ = "chat_channels"
    __table_args__ = (
        in_society("chat_channels", "block_id", "blocks"),
        UniqueConstraint("society_id", "id"),
        one_of("kind", "society", "block", "secretaries", "staff"),
        one_of("who_can_post", "everyone", "moderators"),
        CheckConstraint("(kind = 'block') = (block_id IS NOT NULL)", name="block"),
        Index(
            "uq_chat_channels_kind",
            "society_id",
            "kind",
            "block_id",
            unique=True,
            postgresql_nulls_not_distinct=True,
        ),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    kind: Mapped[str]
    block_id: Mapped[uuid.UUID | None]
    who_can_post: Mapped[str] = mapped_column(default="everyone")
    last_seq: Mapped[int] = mapped_column(BigInteger, default=0)


class ChatMember(Base):
    """What one person set or read in a group. It does not make them a member."""

    __tablename__ = "chat_members"

    channel_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("colony.chat_channels.id"), primary_key=True
    )
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"), primary_key=True)
    last_read_seq: Mapped[int] = mapped_column(BigInteger, default=0)
    is_muted: Mapped[bool] = mapped_column(default=False)
    silenced_until: Mapped[datetime | None]


class ChatMessage(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "chat_messages"
    __table_args__ = (
        in_society("chat_messages", "channel_id", "chat_channels"),
        in_society("chat_messages", "file_id", "files"),
        in_society("chat_messages", "service_request_id", "service_requests"),
        UniqueConstraint("channel_id", "seq"),
        CheckConstraint(
            "body IS NOT NULL OR file_id IS NOT NULL OR removed_at IS NOT NULL", name="content"
        ),
        CheckConstraint("length(body) <= 4000", name="length"),
        Index("ix_chat_messages_sender", "sender_user_id", text("created_at DESC")),
    )

    society_id: Mapped[uuid.UUID]
    channel_id: Mapped[uuid.UUID]
    seq: Mapped[int] = mapped_column(BigInteger)
    sender_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    body: Mapped[str | None]
    file_id: Mapped[uuid.UUID | None]
    reply_to_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.chat_messages.id"))
    service_request_id: Mapped[uuid.UUID | None]
    removed_at: Mapped[datetime | None]
    removed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))


class ChatReport(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "chat_reports"
    __table_args__ = (
        UniqueConstraint("message_id", "reported_by_user_id"),
        one_of("resolution", "removed", "kept"),
        Index("ix_chat_reports_open", "message_id", postgresql_where=text("resolved_at IS NULL")),
    )

    message_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.chat_messages.id"))
    reported_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    reason: Mapped[str]
    resolution: Mapped[str | None]
    resolved_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    resolved_at: Mapped[datetime | None]


class UserBlock(Base):
    """``user_id`` no longer sees chat messages of ``blocked_user_id``."""

    __tablename__ = "user_blocks"
    __table_args__ = (CheckConstraint("user_id <> blocked_user_id", name="not_self"),)

    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"), primary_key=True)
    blocked_user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("colony.users.id"), primary_key=True
    )
    created_at: Mapped[datetime] = mapped_column(default=utc_now)
