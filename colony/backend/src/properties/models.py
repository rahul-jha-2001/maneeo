import uuid
from datetime import date, datetime

from sqlalchemy import BigInteger, CheckConstraint, ForeignKey, Index, UniqueConstraint, text
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import (
    Base,
    CreatedMixin,
    TimestampMixin,
    UUIDPrimaryKeyMixin,
    in_society,
    one_of,
)

# How a person is connected to a flat. HOME relations use the app for that flat; people
# who work in the flat do not, they only come in at the gate.
HOME = ("owner", "tenant", "family")
HELP = ("maid", "cook", "driver", "nanny", "gardener", "helper")


class Society(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "societies"
    __table_args__ = (
        CheckConstraint("visitor_response_seconds BETWEEN 20 AND 300", name="response"),
        CheckConstraint("gate_retention_days BETWEEN 7 AND 365", name="retention"),
        CheckConstraint("request_auto_close_days BETWEEN 1 AND 30", name="auto_close"),
    )

    name: Mapped[str]
    address: Mapped[str | None]
    city: Mapped[str | None]
    state: Mapped[str | None]
    pincode: Mapped[str | None]
    timezone: Mapped[str] = mapped_column(default="Asia/Kolkata")
    visitor_response_seconds: Mapped[int] = mapped_column(default=60)
    gate_retention_days: Mapped[int] = mapped_column(default=90)
    request_auto_close_days: Mapped[int] = mapped_column(default=3)


class SocietyCounter(Base):
    __tablename__ = "society_counters"
    __table_args__ = (one_of("name", "request", "bill", "receipt"),)

    society_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("colony.societies.id"), primary_key=True
    )
    name: Mapped[str] = mapped_column(primary_key=True)
    last_value: Mapped[int] = mapped_column(BigInteger, default=0)


class Block(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "blocks"
    __table_args__ = (UniqueConstraint("society_id", "name"), UniqueConstraint("society_id", "id"))

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    name: Mapped[str]
    sort_order: Mapped[int] = mapped_column(default=0)


class Flat(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "flats"
    __table_args__ = (
        in_society("flats", "block_id", "blocks"),
        UniqueConstraint("society_id", "block_id", "number", postgresql_nulls_not_distinct=True),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("area_sqft > 0", name="area"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    block_id: Mapped[uuid.UUID | None]  # a small society may have no blocks
    number: Mapped[str]
    floor: Mapped[int | None]
    area_sqft: Mapped[int | None]
    flat_type: Mapped[str | None]
    is_active: Mapped[bool] = mapped_column(default=True)


class FlatUser(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    """How a person is connected to a flat, and when. One person can have several."""

    __tablename__ = "flat_users"
    __table_args__ = (
        in_society("flat_users", "flat_id", "flats"),
        in_society("flat_users", "household_of_id", "flat_users"),
        UniqueConstraint("society_id", "id"),
        one_of("relation", *HOME, *HELP),
        one_of("status", "active", "ended"),
        CheckConstraint("ends_on IS NULL OR ends_on >= starts_on", name="dates"),
        CheckConstraint("(status = 'ended') = (ends_on IS NOT NULL)", name="ended_has_date"),
        CheckConstraint("NOT approves_visitors OR lives_here", name="approver_lives_here"),
        CheckConstraint("NOT pays_bills OR sees_bills", name="payer_sees_bills"),
        CheckConstraint("relation = 'family' OR household_of_id IS NULL", name="household"),
        CheckConstraint(
            "relation IN ('owner', 'tenant', 'family') "
            "OR NOT (lives_here OR approves_visitors OR sees_bills)",
            name="help_has_no_rights",
        ),
        Index(
            "uq_flat_users_live",
            "flat_id",
            "user_id",
            unique=True,
            postgresql_where=text("status = 'active'"),
        ),
        Index("ix_flat_users_flat", "society_id", "flat_id"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID]
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"), index=True)
    relation: Mapped[str]
    # Family only: the owner or tenant they live with. Their access ends together.
    household_of_id: Mapped[uuid.UUID | None] = mapped_column(index=True)
    lives_here: Mapped[bool]
    approves_visitors: Mapped[bool]
    sees_bills: Mapped[bool]
    pays_bills: Mapped[bool]
    added_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))
    status: Mapped[str] = mapped_column(default="active")
    starts_on: Mapped[date]
    ends_on: Mapped[date | None]


class SocietyRole(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    """A person's job in a society. What each role may do is in ``access.ROLE_PERMISSIONS``."""

    __tablename__ = "society_roles"
    __table_args__ = (
        in_society("society_roles", "block_id", "blocks"),
        UniqueConstraint("society_id", "id"),
        one_of("role", "admin", "manager", "accountant", "secretary", "worker", "guard"),
        one_of("status", "active", "ended"),
        CheckConstraint("(role = 'secretary') = (block_id IS NOT NULL)", name="secretary_block"),
        CheckConstraint("role = 'guard' OR pin_hash IS NULL", name="pin_is_for_guards"),
        CheckConstraint("(status = 'ended') = (ends_on IS NOT NULL)", name="ended_has_date"),
        Index(
            "uq_society_roles_live",
            "society_id",
            "user_id",
            "role",
            "block_id",
            unique=True,
            postgresql_nulls_not_distinct=True,
            postgresql_where=text("status = 'active'"),
        ),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"), index=True)
    role: Mapped[str]
    block_id: Mapped[uuid.UUID | None]
    # Guards sign in with a PIN on the gate phone and may never use the app.
    pin_hash: Mapped[str | None]
    pin_failures: Mapped[int] = mapped_column(default=0)
    pin_locked_until: Mapped[datetime | None]
    status: Mapped[str] = mapped_column(default="active")
    starts_on: Mapped[date]
    ends_on: Mapped[date | None]


class ParkingSlot(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """A numbered place to park. It belongs to the flat, whoever lives there."""

    __tablename__ = "parking_slots"
    __table_args__ = (
        in_society("parking_slots", "flat_id", "flats"),
        UniqueConstraint("society_id", "number"),
        one_of("kind", "car", "two_wheeler", "any"),
        CheckConstraint("is_active OR flat_id IS NULL", name="in_use"),
        Index("ix_parking_slots_flat", "society_id", "flat_id"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID | None]
    number: Mapped[str]
    kind: Mapped[str]
    is_active: Mapped[bool] = mapped_column(default=True)


class Vehicle(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    __tablename__ = "vehicles"
    __table_args__ = (
        in_society("vehicles", "flat_id", "flats"),
        UniqueConstraint("society_id", "number"),
        one_of("kind", "two_wheeler", "car", "other"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID]
    number: Mapped[str]
    kind: Mapped[str]
