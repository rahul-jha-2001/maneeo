import uuid
from datetime import datetime

from sqlalchemy import ForeignKey, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, one_of, utc_now


class User(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "users"
    __table_args__ = (one_of("language", "en", "hi"),)

    # Both are null after account deletion.
    firebase_uid: Mapped[str | None] = mapped_column(unique=True)
    phone: Mapped[str | None] = mapped_column(unique=True)
    display_name: Mapped[str] = mapped_column(default="")
    language: Mapped[str] = mapped_column(default="en")
    is_active: Mapped[bool] = mapped_column(default=True)
    deleted_at: Mapped[datetime | None]


class PushDevice(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "push_devices"
    __table_args__ = (
        UniqueConstraint("user_id", "installation_id"),
        one_of("platform", "android", "ios"),
    )

    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    installation_id: Mapped[uuid.UUID]
    platform: Mapped[str]
    fcm_token: Mapped[str]
    updated_at: Mapped[datetime] = mapped_column(default=utc_now, onupdate=utc_now)
