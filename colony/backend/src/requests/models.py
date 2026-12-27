import uuid
from datetime import date, datetime

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    UniqueConstraint,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import (
    Base,
    CreatedMixin,
    TimestampMixin,
    UUIDPrimaryKeyMixin,
    in_society,
    one_of,
)


class ServiceCategory(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "service_categories"
    __table_args__ = (
        UniqueConstraint("society_id", "name"),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("target_hours > 0", name="target"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    name: Mapped[str]
    target_hours: Mapped[int] = mapped_column(default=48)
    is_active: Mapped[bool] = mapped_column(default=True)


class WorkerCategory(Base):
    __tablename__ = "worker_categories"
    __table_args__ = (
        in_society("worker_categories", "membership_id", "memberships"),
        in_society("worker_categories", "category_id", "service_categories"),
    )

    society_id: Mapped[uuid.UUID]
    membership_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    category_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)


class ServiceRequest(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "service_requests"
    __table_args__ = (
        in_society("service_requests", "flat_id", "flats"),
        in_society("service_requests", "category_id", "service_categories"),
        in_society("service_requests", "assigned_to_membership_id", "memberships"),
        UniqueConstraint("society_id", "number"),
        UniqueConstraint("society_id", "id"),
        one_of("priority", "normal", "urgent"),
        one_of("status", "queued", "assigned", "visited", "waiting", "done", "closed", "cancelled"),
        one_of("waiting_for", "part", "resident", "vendor", "approval"),
        CheckConstraint("rating BETWEEN 1 AND 5", name="rating"),
        CheckConstraint("flat_id IS NOT NULL OR location_note IS NOT NULL", name="place"),
        CheckConstraint(
            "status NOT IN ('assigned', 'visited', 'waiting') "
            "OR assigned_to_membership_id IS NOT NULL",
            name="has_worker",
        ),
        CheckConstraint(
            "(status = 'waiting') = (waiting_for IS NOT NULL)", name="waiting_has_reason"
        ),
        Index("ix_service_requests_board", "society_id", "status", "due_at"),
        Index("ix_service_requests_worker", "assigned_to_membership_id", "status"),
        Index("ix_service_requests_flat", "flat_id", text("created_at DESC")),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    number: Mapped[int] = mapped_column(BigInteger)
    flat_id: Mapped[uuid.UUID | None]
    location_note: Mapped[str | None]
    category_id: Mapped[uuid.UUID]
    raised_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    title: Mapped[str]
    description: Mapped[str | None]
    priority: Mapped[str] = mapped_column(default="normal")
    status: Mapped[str] = mapped_column(default="queued")
    assigned_to_membership_id: Mapped[uuid.UUID | None]
    waiting_for: Mapped[str | None]
    expected_on: Mapped[date | None]
    due_at: Mapped[datetime]
    done_at: Mapped[datetime | None]
    closed_at: Mapped[datetime | None]
    reopened_count: Mapped[int] = mapped_column(default=0)
    rating: Mapped[int | None]
    version: Mapped[int] = mapped_column(default=1)


class ServiceRequestEvent(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """The timeline. The database refuses updates and deletes."""

    __tablename__ = "service_request_events"
    __table_args__ = (
        in_society("service_request_events", "request_id", "service_requests"),
        in_society("service_request_events", "assigned_to_membership_id", "memberships"),
        UniqueConstraint("society_id", "id"),
        one_of("kind", "created", "assigned", "status", "comment", "reopened", "rated"),
        Index("ix_service_request_events_timeline", "request_id", "created_at"),
    )

    society_id: Mapped[uuid.UUID]
    request_id: Mapped[uuid.UUID]
    kind: Mapped[str]
    from_status: Mapped[str | None]
    to_status: Mapped[str | None]
    assigned_to_membership_id: Mapped[uuid.UUID | None]
    note: Mapped[str | None]
    is_internal: Mapped[bool] = mapped_column(default=False)
    actor_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))


class ServiceRequestFile(Base):
    __tablename__ = "service_request_files"
    __table_args__ = (
        ForeignKeyConstraint(
            ["society_id", "event_id"],
            ["colony.service_request_events.society_id", "colony.service_request_events.id"],
            name="fk_service_request_files_event_id",
        ),
        in_society("service_request_files", "file_id", "files"),
    )

    society_id: Mapped[uuid.UUID]
    event_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    file_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
