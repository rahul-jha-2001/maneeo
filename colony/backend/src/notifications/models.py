import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import ForeignKey, Index, text
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, CreatedMixin, UUIDPrimaryKeyMixin


class Notification(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "notifications"
    __table_args__ = (Index("ix_notifications_inbox", "user_id", text("created_at DESC")),)

    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    kind: Mapped[str]
    title: Mapped[str]
    body: Mapped[str]
    link: Mapped[dict[str, Any]] = mapped_column(default=dict)
    read_at: Mapped[datetime | None]
