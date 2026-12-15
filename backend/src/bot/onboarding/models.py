"""Store-owned WhatsApp routes, private credentials and signup sessions."""

import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    LargeBinary,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY, UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin


class WhatsAppCredential(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "whatsapp_credentials"

    store_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("stores.id"))
    key_version: Mapped[str] = mapped_column(Text)
    wrapped_data_key: Mapped[bytes] = mapped_column(LargeBinary)
    encrypted_payload: Mapped[bytes] = mapped_column(LargeBinary)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class StoreWhatsAppConnection(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "store_whatsapp_connections"
    __table_args__ = (
        UniqueConstraint("id", "store_id", name="uq_whatsapp_connection_store"),
        CheckConstraint(
            "status IN ('provisioning','active','needs_attention','retired')",
            name="ck_whatsapp_status",
        ),
        CheckConstraint(
            "provisioning_step IN ('verified','subscribed','synced','ready')",
            name="ck_whatsapp_step",
        ),
        CheckConstraint(
            "status <> 'active' OR (credential_ref IS NOT NULL AND "
            "provisioning_step = 'ready' AND activated_at IS NOT NULL)",
            name="ck_whatsapp_active",
        ),
        Index(
            "uq_whatsapp_current_store",
            "store_id",
            unique=True,
            postgresql_where=text("status <> 'retired'"),
        ),
        Index(
            "uq_whatsapp_current_number",
            "meta_phone_number_id",
            unique=True,
            postgresql_where=text("status <> 'retired'"),
        ),
        Index("ix_whatsapp_waba", "meta_waba_id"),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("stores.id"))
    connected_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL")
    )
    meta_phone_number_id: Mapped[str] = mapped_column(Text)
    meta_waba_id: Mapped[str] = mapped_column(Text)
    display_phone_number: Mapped[str] = mapped_column(Text)
    verified_name: Mapped[str | None] = mapped_column(Text)
    credential_ref: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("whatsapp_credentials.id"), unique=True
    )
    status: Mapped[str] = mapped_column(Text)
    provisioning_step: Mapped[str] = mapped_column(Text)
    provisioning_deadline: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    last_progress_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    last_error_code: Mapped[str | None] = mapped_column(Text)
    retired_reason: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    activated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    disconnected_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    first_reply_verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class WhatsAppSignupSession(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "whatsapp_signup_sessions"
    __table_args__ = (
        ForeignKeyConstraint(
            ["connection_id", "store_id"],
            ["store_whatsapp_connections.id", "store_whatsapp_connections.store_id"],
            name="fk_whatsapp_signup_connection_store",
        ),
        CheckConstraint(
            "status IN ('open','choosing_number','processing','completed',"
            "'cancelled','expired','failed')",
            name="ck_whatsapp_signup_status",
        ),
        CheckConstraint("expires_at > created_at", name="ck_whatsapp_signup_expiry"),
        Index("ix_whatsapp_signup_store", "store_id", "created_at"),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("stores.id"))
    initiated_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    connection_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True))
    handoff_digest: Mapped[bytes] = mapped_column(LargeBinary, unique=True)
    handoff_used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    browser_session_digest: Mapped[bytes | None] = mapped_column(LargeBinary, unique=True)
    credential_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("whatsapp_credentials.id"), unique=True
    )
    meta_waba_id: Mapped[str | None] = mapped_column(Text)
    candidate_phone_number_ids: Mapped[list[str] | None] = mapped_column(ARRAY(Text))
    status: Mapped[str] = mapped_column(Text, server_default="open")
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    processing_started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_error_code: Mapped[str | None] = mapped_column(Text)
