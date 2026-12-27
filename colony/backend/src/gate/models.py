import uuid
from datetime import datetime

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    ForeignKey,
    Index,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import (
    Base,
    CreatedMixin,
    UUIDPrimaryKeyMixin,
    in_society,
    one_of,
)


class Gate(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "gates"
    __table_args__ = (UniqueConstraint("society_id", "name"), UniqueConstraint("society_id", "id"))

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    name: Mapped[str]
    is_active: Mapped[bool] = mapped_column(default=True)


class GateDevice(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """The shared phone at a gate. A one-time code is exchanged for its long-lived token."""

    __tablename__ = "gate_devices"
    __table_args__ = (
        in_society("gate_devices", "gate_id", "gates"),
        UniqueConstraint("society_id", "id"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    gate_id: Mapped[uuid.UUID]
    label: Mapped[str]
    enrol_code_hash: Mapped[str | None] = mapped_column(unique=True)
    enrol_expires_at: Mapped[datetime | None]
    token_hash: Mapped[str | None] = mapped_column(unique=True)
    enrolled_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    last_seen_at: Mapped[datetime | None]
    revoked_at: Mapped[datetime | None]


class GuardShift(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "guard_shifts"
    __table_args__ = (
        in_society("guard_shifts", "gate_device_id", "gate_devices"),
        in_society("guard_shifts", "membership_id", "memberships"),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("ended_at IS NULL OR ended_at >= started_at", name="times"),
        Index(
            "uq_guard_shifts_open",
            "gate_device_id",
            unique=True,
            postgresql_where=text("ended_at IS NULL"),
        ),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    gate_device_id: Mapped[uuid.UUID]
    membership_id: Mapped[uuid.UUID]
    pin_verified: Mapped[bool]
    started_at: Mapped[datetime]
    ended_at: Mapped[datetime | None]


class VisitorPass(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "visitor_passes"
    __table_args__ = (
        in_society("visitor_passes", "flat_id", "flats"),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("code ~ '^[0-9]{6}$'", name="code"),
        CheckConstraint("max_entries BETWEEN 1 AND 50", name="max_entries"),
        CheckConstraint("valid_until > valid_from", name="dates"),
        CheckConstraint("used_entries BETWEEN 0 AND max_entries", name="used"),
        one_of("status", "active", "cancelled", "finished"),
        Index(
            "uq_visitor_passes_code",
            "society_id",
            "code",
            unique=True,
            postgresql_where=text("status = 'active'"),
        ),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID]
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    visitor_name: Mapped[str | None]
    code: Mapped[str]
    valid_from: Mapped[datetime]
    valid_until: Mapped[datetime]
    max_entries: Mapped[int] = mapped_column(default=1)
    used_entries: Mapped[int] = mapped_column(default=0)
    status: Mapped[str] = mapped_column(default="active")


class DailyHelp(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "daily_help"
    __table_args__ = (
        in_society("daily_help", "photo_file_id", "files"),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("code ~ '^[0-9]{4}$'", name="code"),
        Index(
            "uq_daily_help_code",
            "society_id",
            "code",
            unique=True,
            postgresql_where=text("is_active"),
        ),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    name: Mapped[str]
    phone: Mapped[str | None]
    work_type: Mapped[str]
    code: Mapped[str]
    photo_file_id: Mapped[uuid.UUID | None]
    is_active: Mapped[bool] = mapped_column(default=True)


class DailyHelpFlat(Base):
    __tablename__ = "daily_help_flats"
    __table_args__ = (
        in_society("daily_help_flats", "daily_help_id", "daily_help"),
        in_society("daily_help_flats", "flat_id", "flats"),
    )

    society_id: Mapped[uuid.UUID]
    daily_help_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    flat_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)


class GateVisit(Base, UUIDPrimaryKeyMixin):
    """One arrival. A trigger refuses deletes and edits to what the guard first wrote."""

    __tablename__ = "gate_visits"
    __table_args__ = (
        in_society("gate_visits", "gate_id", "gates"),
        in_society("gate_visits", "photo_file_id", "files"),
        in_society("gate_visits", "pass_id", "visitor_passes"),
        in_society("gate_visits", "daily_help_id", "daily_help"),
        UniqueConstraint("society_id", "id"),
        one_of("kind", "guest", "delivery", "cab", "service", "daily_help"),
        one_of("status", "waiting", "approved", "refused", "inside", "left"),
        CheckConstraint("party_size BETWEEN 1 AND 50", name="party_size"),
        Index("ix_gate_visits_register", "society_id", text("arrived_at DESC")),
        Index("ix_gate_visits_inside", "society_id", postgresql_where=text("status = 'inside'")),
        Index("ix_gate_visits_purge", "arrived_at", postgresql_where=text("purged_at IS NULL")),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    gate_id: Mapped[uuid.UUID]
    kind: Mapped[str]
    visitor_name: Mapped[str | None]
    visitor_phone: Mapped[str | None]
    vehicle_number: Mapped[str | None]
    company: Mapped[str | None]
    party_size: Mapped[int] = mapped_column(default=1)
    photo_file_id: Mapped[uuid.UUID | None]
    pass_id: Mapped[uuid.UUID | None]
    daily_help_id: Mapped[uuid.UUID | None]
    status: Mapped[str]
    arrived_at: Mapped[datetime]
    received_at: Mapped[datetime] = mapped_column(server_default=func.now())
    recorded_offline: Mapped[bool] = mapped_column(default=False)
    entered_at: Mapped[datetime | None]
    left_at: Mapped[datetime | None]
    purged_at: Mapped[datetime | None]


class GateVisitFlat(Base):
    __tablename__ = "gate_visit_flats"
    __table_args__ = (
        in_society("gate_visit_flats", "visit_id", "gate_visits"),
        in_society("gate_visit_flats", "flat_id", "flats"),
        one_of("decision", "pending", "approved", "refused", "no_response"),
        one_of("decided_via", "app", "phone_call", "pass", "daily_help"),
        one_of("resident_check", "confirmed", "disputed"),
        CheckConstraint(
            "decision NOT IN ('approved', 'refused') "
            "OR (decided_via IS NOT NULL AND decided_at IS NOT NULL)",
            name="decided",
        ),
        Index("ix_gate_visit_flats_flat", "society_id", "flat_id"),
    )

    society_id: Mapped[uuid.UUID]
    visit_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    flat_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    decision: Mapped[str] = mapped_column(default="pending")
    decided_via: Mapped[str | None]
    decided_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    decided_at: Mapped[datetime | None]
    resident_check: Mapped[str | None]
    resident_check_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("colony.users.id", name="fk_gate_visit_flats_resident_check_by")
    )
    resident_check_at: Mapped[datetime | None]


class GateEvent(Base, UUIDPrimaryKeyMixin):
    """The permanent register. No personal details; the database refuses changes."""

    __tablename__ = "gate_events"
    __table_args__ = (
        in_society("gate_events", "visit_id", "gate_visits"),
        in_society("gate_events", "flat_id", "flats"),
        in_society("gate_events", "guard_shift_id", "guard_shifts"),
        in_society("gate_events", "gate_device_id", "gate_devices"),
        UniqueConstraint("gate_device_id", "device_seq"),
        one_of(
            "kind",
            "arrived",
            "approved",
            "refused",
            "no_response",
            "entered",
            "left",
            "corrected",
            "confirmed",
            "disputed",
            "purged",
        ),
        CheckConstraint("(gate_device_id IS NULL) = (device_seq IS NULL)", name="device_seq"),
        CheckConstraint("gate_device_id IS NULL OR guard_shift_id IS NOT NULL", name="shift"),
        Index("ix_gate_events_visit", "visit_id", "occurred_at"),
    )

    society_id: Mapped[uuid.UUID]
    visit_id: Mapped[uuid.UUID]
    kind: Mapped[str]
    flat_id: Mapped[uuid.UUID | None]
    guard_shift_id: Mapped[uuid.UUID | None]
    actor_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    gate_device_id: Mapped[uuid.UUID | None]
    device_seq: Mapped[int | None] = mapped_column(BigInteger)
    occurred_at: Mapped[datetime]
    received_at: Mapped[datetime] = mapped_column(server_default=func.now())


class GateCorrection(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "gate_corrections"
    __table_args__ = (
        in_society("gate_corrections", "visit_id", "gate_visits"),
        in_society("gate_corrections", "guard_shift_id", "guard_shifts"),
        one_of(
            "field",
            "visitor_name",
            "visitor_phone",
            "vehicle_number",
            "company",
            "party_size",
            "left_at",
        ),
        CheckConstraint(
            "corrected_by_user_id IS NOT NULL OR guard_shift_id IS NOT NULL", name="has_author"
        ),
    )

    society_id: Mapped[uuid.UUID]
    visit_id: Mapped[uuid.UUID] = mapped_column(index=True)
    field: Mapped[str]
    new_value: Mapped[str | None]  # cleared with the visit's personal details
    reason: Mapped[str]
    corrected_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    guard_shift_id: Mapped[uuid.UUID | None]
