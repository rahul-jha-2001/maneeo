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


class Organization(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "organizations"

    name: Mapped[str]
    contact_phone: Mapped[str | None]


class OrganizationMember(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "organization_members"
    __table_args__ = (
        one_of("role", "owner", "viewer"),
        one_of("status", "invited", "active", "removed"),
        CheckConstraint("status <> 'active' OR user_id IS NOT NULL", name="active_has_user"),
        Index(
            "uq_organization_members_live",
            "organization_id",
            "phone",
            unique=True,
            postgresql_where=text("status <> 'removed'"),
        ),
    )

    organization_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.organizations.id"))
    user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"), index=True)
    phone: Mapped[str]
    role: Mapped[str]
    status: Mapped[str]


class Society(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "societies"
    __table_args__ = (
        CheckConstraint("visitor_response_seconds BETWEEN 20 AND 300", name="response"),
        CheckConstraint("gate_retention_days BETWEEN 7 AND 365", name="retention"),
        CheckConstraint("request_auto_close_days BETWEEN 1 AND 30", name="auto_close"),
        CheckConstraint(
            "organization_id IS NOT NULL OR handed_over_at IS NOT NULL", name="managed"
        ),
    )

    # Null after the builder hands the property to its residents.
    organization_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("colony.organizations.id"), index=True
    )
    name: Mapped[str]
    address: Mapped[str | None]
    city: Mapped[str | None]
    state: Mapped[str | None]
    pincode: Mapped[str | None]
    timezone: Mapped[str] = mapped_column(default="Asia/Kolkata")
    visitor_response_seconds: Mapped[int] = mapped_column(default=60)
    visitor_photo_required: Mapped[bool] = mapped_column(default=True)
    gate_retention_days: Mapped[int] = mapped_column(default=90)
    request_auto_close_days: Mapped[int] = mapped_column(default=3)
    handed_over_at: Mapped[datetime | None]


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
        UniqueConstraint("block_id", "number"),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("area_sqft > 0", name="area"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    block_id: Mapped[uuid.UUID]
    number: Mapped[str]
    floor: Mapped[int | None]
    area_sqft: Mapped[int | None]
    flat_type: Mapped[str | None]
    is_active: Mapped[bool] = mapped_column(default=True)


class Membership(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    """Someone who works for or runs the property. Residents are in Occupancy."""

    __tablename__ = "memberships"
    __table_args__ = (
        in_society("memberships", "block_id", "blocks"),
        UniqueConstraint("society_id", "id"),
        one_of("role", "admin", "manager", "treasurer", "secretary", "worker", "guard"),
        one_of("status", "invited", "active", "removed"),
        CheckConstraint("(role = 'secretary') = (block_id IS NOT NULL)", name="secretary_block"),
        CheckConstraint("role = 'guard' OR pin_hash IS NULL", name="pin_is_for_guards"),
        CheckConstraint(
            "role = 'guard' OR phone IS NOT NULL OR status = 'removed'", name="has_phone"
        ),
        # Guards sign in with a PIN on the gate phone and may never have an account.
        CheckConstraint(
            "role = 'guard' OR status <> 'active' OR user_id IS NOT NULL", name="active_has_user"
        ),
        Index(
            "uq_memberships_live",
            "society_id",
            "phone",
            "role",
            "block_id",
            unique=True,
            postgresql_nulls_not_distinct=True,
            postgresql_where=text("status <> 'removed' AND phone IS NOT NULL"),
        ),
        Index("ix_memberships_phone", "phone", postgresql_where=text("status = 'invited'")),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"), index=True)
    name: Mapped[str]
    phone: Mapped[str | None]
    role: Mapped[str]
    block_id: Mapped[uuid.UUID | None]
    pin_hash: Mapped[str | None]
    pin_failures: Mapped[int] = mapped_column(default=0)
    pin_locked_until: Mapped[datetime | None]
    status: Mapped[str]


class Occupancy(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    """Who owns or lives in a flat, and when."""

    __tablename__ = "occupancies"
    __table_args__ = (
        in_society("occupancies", "flat_id", "flats"),
        in_society("occupancies", "household_of_id", "occupancies"),
        UniqueConstraint("society_id", "id"),
        one_of("relation", "owner", "tenant", "family"),
        one_of("status", "invited", "active", "ended"),
        CheckConstraint("ends_on IS NULL OR ends_on >= starts_on", name="dates"),
        CheckConstraint("status <> 'ended' OR ends_on IS NOT NULL", name="ended_has_date"),
        CheckConstraint("status <> 'active' OR user_id IS NOT NULL", name="active_has_user"),
        CheckConstraint("NOT approves_visitors OR lives_here", name="approver_lives_here"),
        CheckConstraint("relation = 'family' OR household_of_id IS NULL", name="household"),
        Index(
            "uq_occupancies_live",
            "flat_id",
            "phone",
            unique=True,
            postgresql_where=text("status <> 'ended' AND phone IS NOT NULL"),
        ),
        Index("ix_occupancies_flat", "society_id", "flat_id"),
        Index("ix_occupancies_phone", "phone", postgresql_where=text("status = 'invited'")),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID]
    user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"), index=True)
    name: Mapped[str]
    phone: Mapped[str | None]
    relation: Mapped[str]
    # Family only: the owner or tenant they live with. Their access ends together.
    household_of_id: Mapped[uuid.UUID | None] = mapped_column(index=True)
    lives_here: Mapped[bool]
    approves_visitors: Mapped[bool]
    sees_bills: Mapped[bool]
    status: Mapped[str]
    starts_on: Mapped[date]
    ends_on: Mapped[date | None]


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
