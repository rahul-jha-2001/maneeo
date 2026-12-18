import uuid
from datetime import date, datetime

from sqlalchemy import Date, DateTime, ForeignKey, Index, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin


class Licence(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "licences"
    __table_args__ = (Index("ix_licences_premises_id", "premises_id"),)

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    licence_type: Mapped[str] = mapped_column(String(32), nullable=False)
    number: Mapped[str] = mapped_column(String(128), nullable=False)
    holder_name: Mapped[str] = mapped_column(String(255), nullable=False)
    issued_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    valid_until: Mapped[date | None] = mapped_column(Date, nullable=True)
    status: Mapped[str] = mapped_column(String(16), default="active", nullable=False)
    document_file_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.files.id", ondelete="SET NULL"),
        nullable=True,
    )


class Pharmacist(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "pharmacists"
    __table_args__ = (Index("ix_pharmacists_premises_id", "premises_id"),)

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    registration_number: Mapped[str] = mapped_column(String(128), nullable=False)
    council: Mapped[str] = mapped_column(
        String(255),
        default="UP Pharmacy Council",
        nullable=False,
    )
    photo_file_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.files.id", ondelete="SET NULL"),
        nullable=True,
    )
    assigned_from: Mapped[date | None] = mapped_column(Date, nullable=True)
    assigned_until: Mapped[date | None] = mapped_column(Date, nullable=True)
    status: Mapped[str] = mapped_column(String(16), default="active", nullable=False)
    publish_consent_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )


def is_active_pharmacist(p: Pharmacist, today: date) -> bool:
    if p.status != "active":
        return False
    if p.assigned_until is not None and p.assigned_until < today:
        return False
    return True
