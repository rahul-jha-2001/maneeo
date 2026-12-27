import uuid
from datetime import datetime

from sqlalchemy import CheckConstraint, ForeignKey, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, CreatedMixin, UUIDPrimaryKeyMixin, one_of


class StoredFile(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "files"
    __table_args__ = (
        UniqueConstraint("society_id", "id"),
        one_of("purpose", "visitor", "request", "notice", "chat", "expense", "daily_help"),
        CheckConstraint("size_bytes > 0", name="size"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    purpose: Mapped[str]
    storage_key: Mapped[str] = mapped_column(unique=True)
    content_type: Mapped[str]
    size_bytes: Mapped[int]
    uploaded_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    deleted_at: Mapped[datetime | None]
