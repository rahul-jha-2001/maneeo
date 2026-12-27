import uuid
from datetime import date, datetime

from sqlalchemy import CheckConstraint, ForeignKey, Index, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, in_society


class StaffAttendance(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    """One person in one job on one day."""

    __tablename__ = "staff_attendance"
    __table_args__ = (
        in_society("staff_attendance", "role_id", "society_roles"),
        UniqueConstraint("role_id", "work_date"),
        CheckConstraint("left_at >= came_at", name="times"),
        CheckConstraint("came_at IS NOT NULL OR left_at IS NULL", name="came_first"),
        Index("ix_staff_attendance_day", "society_id", "work_date"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    role_id: Mapped[uuid.UUID]
    work_date: Mapped[date]
    came_at: Mapped[datetime | None]
    left_at: Mapped[datetime | None]
    marked_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    note: Mapped[str | None]
