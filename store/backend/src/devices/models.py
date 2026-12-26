import uuid
from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, String, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin, utc_now


class DevicePushToken(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "device_push_tokens"
    __table_args__ = (
        UniqueConstraint("user_id", "device_id", name="uq_device_push_tokens_user_device"),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    device_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    fcm_token: Mapped[str] = mapped_column(String(4096), nullable=False)
    # The app's language when it registered; push text is written in it.
    language: Mapped[str] = mapped_column(String(8), nullable=False, server_default="en")
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, onupdate=utc_now, nullable=False
    )
