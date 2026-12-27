import uuid
from datetime import UTC, datetime
from typing import Any

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    MetaData,
    Text,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

SCHEMA = "colony"
NAMING_CONVENTION: dict[str, str] = {
    "ix": "ix_%(column_0_label)s",
    "uq": "uq_%(table_name)s_%(column_0_N_name)s",
    "ck": "ck_%(table_name)s_%(constraint_name)s",
    "fk": "fk_%(table_name)s_%(column_0_name)s_%(referred_table_name)s",
    "pk": "pk_%(table_name)s",
}


def utc_now() -> datetime:
    return datetime.now(UTC)


class Base(DeclarativeBase):
    metadata = MetaData(schema=SCHEMA, naming_convention=NAMING_CONVENTION)
    type_annotation_map = {
        str: Text,
        uuid.UUID: UUID(as_uuid=True),
        datetime: DateTime(timezone=True),
        dict[str, Any]: JSONB,
    }


class UUIDPrimaryKeyMixin:
    id: Mapped[uuid.UUID] = mapped_column(primary_key=True, default=uuid.uuid4)


class CreatedMixin:
    created_at: Mapped[datetime] = mapped_column(default=utc_now)


class TimestampMixin(CreatedMixin):
    updated_at: Mapped[datetime] = mapped_column(default=utc_now, onupdate=utc_now)


def one_of(column: str, *values: str) -> CheckConstraint:
    """CHECK that a text column holds one of ``values`` (NULL is allowed)."""
    allowed = ", ".join(f"'{value}'" for value in values)
    return CheckConstraint(f"{column} IN ({allowed})", name=column)


def in_society(table: str, column: str, target: str) -> ForeignKeyConstraint:
    """Reference to a row of the SAME society: (society_id, column) -> target."""
    return ForeignKeyConstraint(
        ["society_id", column],
        [f"{SCHEMA}.{target}.society_id", f"{SCHEMA}.{target}.id"],
        name=f"fk_{table}_{column}",
    )


class Job(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """Background work saved in the same transaction as the change that caused it."""

    __tablename__ = "jobs"
    __table_args__ = (
        Index("ix_jobs_due", "run_after", postgresql_where=text("finished_at IS NULL")),
    )

    kind: Mapped[str]
    payload: Mapped[dict[str, Any]]
    run_after: Mapped[datetime] = mapped_column(default=utc_now)
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    locked_until: Mapped[datetime | None]
    finished_at: Mapped[datetime | None]
    last_error: Mapped[str | None]


class AuditEvent(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "audit_events"
    __table_args__ = (
        CheckConstraint("society_id IS NOT NULL OR organization_id IS NOT NULL", name="scope"),
        Index("ix_audit_events_society", "society_id", text("created_at DESC")),
    )

    society_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.societies.id"))
    organization_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.organizations.id"))
    actor_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    action: Mapped[str]
    entity_type: Mapped[str]
    entity_id: Mapped[uuid.UUID | None]
    details: Mapped[dict[str, Any]] = mapped_column(default=dict)
