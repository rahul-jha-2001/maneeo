"""Bot database models: bot_conversations and chat messages (spec §7)."""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

import src.bot.onboarding.models  # noqa: F401
from src.shared.models import Base, utc_now


class BotConversation(Base):
    __tablename__ = "bot_conversations"
    whatsapp_connection_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True))
    bot_paused_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    __table_args__ = (
        ForeignKeyConstraint(
            ["whatsapp_connection_id", "store_id"],
            ["store_whatsapp_connections.id", "store_whatsapp_connections.store_id"],
            name="fk_bot_conversations_whatsapp_store",
        ),
        UniqueConstraint("store_id", "customer_phone", name="uq_bot_conversations_store_phone"),
        # Target of the messages' composite FK: a message's store is its conversation's store.
        UniqueConstraint("id", "store_id", name="uq_bot_conversations_id_store"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("stores.id", ondelete="CASCADE"), nullable=False, index=True
    )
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


class BotChatMessage(Base):
    __tablename__ = "bot_chat_messages"
    whatsapp_connection_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True))
    failure_reason: Mapped[str | None] = mapped_column(Text)
    author: Mapped[str] = mapped_column(Text, server_default="bot")
    __table_args__ = (
        ForeignKeyConstraint(
            ["whatsapp_connection_id", "store_id"],
            ["store_whatsapp_connections.id", "store_whatsapp_connections.store_id"],
            name="fk_bot_chat_messages_whatsapp_store",
        ),
        CheckConstraint("author IN ('customer','bot','owner')", name="ck_bot_chat_messages_author"),
        # already_seen and the pending and unique indexes are scoped by store_id, so a
        # message must never carry a store other than its conversation's.
        ForeignKeyConstraint(
            ["conversation_id", "store_id"],
            ["bot_conversations.id", "bot_conversations.store_id"],
            ondelete="CASCADE",
            name="fk_bot_chat_messages_conversation_store",
        ),
        CheckConstraint(
            "direction IN ('in', 'out')",
            name="ck_bot_chat_messages_direction",
        ),
        CheckConstraint(
            "send_status IS NULL OR send_status IN ('pending', 'sent', 'failed')",
            name="ck_bot_chat_messages_send_status",
        ),
        Index(
            "ix_bot_chat_messages_conversation_created",
            "conversation_id",
            "created_at",
        ),
        Index(
            "ix_bot_chat_messages_pending",
            "store_id",
            postgresql_where=text("send_status = 'pending'"),
        ),
        Index(
            "uq_bot_chat_messages_outbox_event",
            "store_id",
            "outbox_event_id",
            unique=True,
            postgresql_where=text("outbox_event_id IS NOT NULL"),
        ),
        Index(
            "uq_bot_chat_messages_whatsapp_id",
            "store_id",
            "whatsapp_message_id",
            unique=True,
            postgresql_where=text("whatsapp_message_id IS NOT NULL"),
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    store_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    conversation_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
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
