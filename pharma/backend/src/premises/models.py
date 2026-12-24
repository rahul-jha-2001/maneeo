import uuid
from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, Index, String, Text, UniqueConstraint, func, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now


class Premises(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "premises"

    slug: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    owner_name: Mapped[str | None] = mapped_column(String(255), nullable=True)
    address_line1: Mapped[str | None] = mapped_column(String(255), nullable=True)
    address_line2: Mapped[str | None] = mapped_column(String(255), nullable=True)
    city: Mapped[str | None] = mapped_column(String(128), nullable=True)
    pincode: Mapped[str | None] = mapped_column(String(16), nullable=True)
    district: Mapped[str | None] = mapped_column(String(128), nullable=True)
    jurisdiction: Mapped[str] = mapped_column(String(16), default="IN-UP", nullable=False)
    pharmacy_type: Mapped[str] = mapped_column(String(32), default="retail", nullable=False)
    contact_phone: Mapped[str | None] = mapped_column(String(32), nullable=True)
    contact_email: Mapped[str | None] = mapped_column(String(255), nullable=True)
    current_publication_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    stock_verified_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    last_publish_error: Mapped[str | None] = mapped_column(Text, nullable=True)
    # The name in the last publish: a saved name that differs is not live yet.
    published_name: Mapped[str | None] = mapped_column(Text, nullable=True)
    link_changed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    link_notice_dismissed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    suspended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    suspended_reason: Mapped[str | None] = mapped_column(Text, nullable=True)
    closed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    @property
    def name_publish_pending(self) -> bool:
        return self.published_name is not None and self.published_name != self.name

    @property
    def link_notice_pending(self) -> bool:
        return self.link_changed_at is not None and (
            self.link_notice_dismissed_at is None
            or self.link_notice_dismissed_at < self.link_changed_at
        )


class Membership(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "memberships"
    __table_args__ = (
        UniqueConstraint("premises_id", "user_id", name="uq_memberships_premises_user"),
        Index(
            "uq_memberships_premises_invited_phone",
            "premises_id",
            "invited_phone",
            unique=True,
            postgresql_where=text("status = 'invited'"),
        ),
        Index("ix_memberships_invited_phone", "invited_phone"),
    )

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.users.id", ondelete="CASCADE"),
        nullable=True,
    )
    invited_phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    role: Mapped[str] = mapped_column(String(16), nullable=False)
    status: Mapped[str] = mapped_column(String(16), nullable=False)


class PremisesSlugAlias(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "premises_slug_aliases"
    __table_args__ = (Index("ix_premises_slug_aliases_premises_id", "premises_id"),)

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    slug: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        server_default=func.now(),
        nullable=False,
    )
