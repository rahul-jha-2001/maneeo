import uuid
from datetime import datetime

from sqlalchemy import ForeignKey, Index, UniqueConstraint, text
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin, in_society, utc_now


class Notice(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "notices"
    __table_args__ = (
        UniqueConstraint("society_id", "id"),
        Index("ix_notices_feed", "society_id", text("published_at DESC")),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    title: Mapped[str]
    body: Mapped[str]
    is_urgent: Mapped[bool] = mapped_column(default=False)
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    published_at: Mapped[datetime] = mapped_column(default=utc_now)
    expires_at: Mapped[datetime | None]
    withdrawn_at: Mapped[datetime | None]


class NoticeBlock(Base):
    """Who a notice is for. No rows means the whole society."""

    __tablename__ = "notice_blocks"
    __table_args__ = (
        in_society("notice_blocks", "notice_id", "notices"),
        in_society("notice_blocks", "block_id", "blocks"),
    )

    society_id: Mapped[uuid.UUID]
    notice_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    block_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)


class NoticeFile(Base):
    __tablename__ = "notice_files"
    __table_args__ = (
        in_society("notice_files", "notice_id", "notices"),
        in_society("notice_files", "file_id", "files"),
    )

    society_id: Mapped[uuid.UUID]
    notice_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    file_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)


class NoticeRead(Base):
    __tablename__ = "notice_reads"

    notice_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.notices.id"), primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"), primary_key=True)
    read_at: Mapped[datetime] = mapped_column(default=utc_now)
