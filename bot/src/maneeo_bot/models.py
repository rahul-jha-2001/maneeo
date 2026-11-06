"""Bot database models: conversations and chat messages (spec §7)."""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column


class Base(DeclarativeBase):
    pass


def send_status_is_pending() -> Any:
    return text("send_status = 'pending'")


def not_null(column: str) -> Any:
    return text(f"{column} IS NOT NULL")


def utc_now() -> datetime:
    from datetime import UTC

    return datetime.now(UTC)


class Conversation(Base):
    __tablename__ = "conversations"
    __table_args__ = (
        UniqueConstraint("store_id", "customer_phone", name="uq_conversations_store_phone"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    store_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False, index=True)
    customer_phone: Mapped[str] = mapped_column(String(16), nullable=False)
    thread_seq: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    last_message_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    seed_cart: Mapped[list[dict[str, Any]] | None] = mapped_column(
        JSONB, nullable=True, default=None
    )


class ChatMessage(Base):
    __tablename__ = "chat_messages"
    __table_args__ = (
        CheckConstraint(
            "direction IN ('in', 'out')",
            name="ck_chat_messages_direction",
        ),
        CheckConstraint(
            "send_status IS NULL OR send_status IN ('pending', 'sent', 'failed')",
            name="ck_chat_messages_send_status",
        ),
        Index(
            "ix_chat_messages_conversation_created",
            "conversation_id",
            "created_at",
        ),
        Index(
            "ix_chat_messages_pending",
            "store_id",
            postgresql_where=send_status_is_pending(),
        ),
        Index(
            "uq_chat_messages_outbox_event",
            "store_id",
            "outbox_event_id",
            unique=True,
            postgresql_where=not_null("outbox_event_id"),
        ),
        Index(
            "uq_chat_messages_whatsapp_id",
            "store_id",
            "whatsapp_message_id",
            unique=True,
            postgresql_where=not_null("whatsapp_message_id"),
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    store_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    conversation_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("conversations.id", ondelete="CASCADE"),
        nullable=False,
    )
    direction: Mapped[str] = mapped_column(String(8), nullable=False)
    kind: Mapped[str] = mapped_column(String(20), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    payload: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    whatsapp_message_id: Mapped[str | None] = mapped_column(String(100), nullable=True)
    outbox_event_id: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    send_status: Mapped[str | None] = mapped_column(String(8), nullable=True)
    # An incoming message's parses: what the model said, what was kept, how long it took.
    parse: Mapped[list[dict[str, Any]] | None] = mapped_column(JSONB, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
