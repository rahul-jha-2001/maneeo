import datetime
import uuid
from typing import TYPE_CHECKING, Any

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin
from src.stores.public_page import PUBLIC_SLUG_FALLBACK, new_public_slug
from src.stores.types import StockPolicy, StoreType

if TYPE_CHECKING:
    from src.identity.models import User


class Store(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "stores"
    __table_args__ = (
        CheckConstraint(
            "store_type IN ('kirana_grocery', 'pharmacy', 'stationery', 'hardware', "
            "'clothing', 'electronics_mobile', 'food_beverage', 'general_retail')",
            name="chk_stores_store_type",
        ),
        CheckConstraint(
            "stock_policy IN ('allow', 'warn', 'block')",
            name="chk_stores_stock_policy",
        ),
    )

    name: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
    )
    currency_code: Mapped[str] = mapped_column(
        String(3),
        default="INR",
        nullable=False,
    )
    store_type: Mapped[StoreType] = mapped_column(
        String(40),
        nullable=False,
    )
    stock_policy: Mapped[StockPolicy] = mapped_column(
        String(10),
        default="warn",
        server_default="warn",
        nullable=False,
    )
    join_code: Mapped[str] = mapped_column(
        String(6),
        unique=True,
        nullable=False,
        index=True,
    )
    # Set once, from the name at creation: Meta keeps the URL, so a rename leaves it.
    public_slug: Mapped[str] = mapped_column(
        String(64),
        default=lambda context: new_public_slug(context.get_current_parameters()["name"]),
        # Only for an older API image inserting during a deploy or after a rollback.
        server_default=text(PUBLIC_SLUG_FALLBACK),
        unique=True,
        nullable=False,
    )

    memberships: Mapped[list["StoreMembership"]] = relationship(
        "StoreMembership",
        back_populates="store",
        cascade="all, delete-orphan",
    )


class Role(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "roles"

    code: Mapped[str] = mapped_column(
        String(50),
        unique=True,
        nullable=False,
        index=True,
    )
    name: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
    )
    description: Mapped[str] = mapped_column(
        Text,
        nullable=False,
    )

    permissions: Mapped[list["Permission"]] = relationship(
        "Permission",
        secondary="role_permissions",
        back_populates="roles",
        lazy="selectin",
    )


class Permission(Base):
    __tablename__ = "permissions"

    code: Mapped[str] = mapped_column(
        String(100),
        primary_key=True,
    )
    description: Mapped[str] = mapped_column(
        Text,
        nullable=False,
    )

    roles: Mapped[list[Role]] = relationship(
        "Role",
        secondary="role_permissions",
        back_populates="permissions",
    )


class RolePermission(Base):
    __tablename__ = "role_permissions"

    role_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("roles.id", ondelete="CASCADE"),
        primary_key=True,
    )
    permission_code: Mapped[str] = mapped_column(
        String(100),
        ForeignKey("permissions.code", ondelete="CASCADE"),
        primary_key=True,
    )


class StoreMembership(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "store_memberships"
    __table_args__ = (
        UniqueConstraint("store_id", "user_id", name="uq_store_memberships_store_user"),
        Index(
            "uq_store_single_owner",
            "store_id",
            unique=True,
            postgresql_where=(text("membership_type = 'owner'")),
        ),
        CheckConstraint(
            "membership_type IN ('owner', 'staff')",
            name="chk_store_memberships_type",
        ),
        CheckConstraint(
            "status IN ('active', 'suspended')",
            name="chk_store_memberships_status",
        ),
        CheckConstraint(
            "membership_type != 'owner' OR status = 'active'",
            name="chk_store_memberships_owner_active",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    membership_type: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
    )
    status: Mapped[str] = mapped_column(
        String(20),
        default="active",
        nullable=False,
    )
    version: Mapped[int] = mapped_column(
        Integer,
        default=1,
        nullable=False,
    )
    approved_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    approved_at: Mapped[datetime.datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
    )

    store: Mapped[Store] = relationship(
        "Store",
        back_populates="memberships",
    )
    user: Mapped["User"] = relationship(
        "User",
        foreign_keys=[user_id],
    )
    approved_by: Mapped["User | None"] = relationship(
        "User",
        foreign_keys=[approved_by_user_id],
    )
    roles: Mapped[list[Role]] = relationship(
        "Role",
        secondary="membership_roles",
        lazy="selectin",
    )


class MembershipRole(Base):
    __tablename__ = "membership_roles"

    membership_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("store_memberships.id", ondelete="CASCADE"),
        primary_key=True,
    )
    role_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("roles.id", ondelete="CASCADE"),
        primary_key=True,
    )
    assigned_by_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    assigned_at: Mapped[datetime.datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
    )


class StoreAccessRequest(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "store_access_requests"
    __table_args__ = (
        Index(
            "uq_store_access_requests_pending",
            "store_id",
            "user_id",
            unique=True,
            postgresql_where=(text("status = 'pending'")),
        ),
        CheckConstraint(
            "status IN ('pending', 'approved', 'rejected')",
            name="chk_store_access_requests_status",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    status: Mapped[str] = mapped_column(
        String(20),
        default="pending",
        nullable=False,
    )
    version: Mapped[int] = mapped_column(
        Integer,
        default=1,
        nullable=False,
    )
    requested_at: Mapped[datetime.datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
    )
    decided_at: Mapped[datetime.datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
    )
    decided_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )

    store: Mapped[Store] = relationship("Store")
    user: Mapped["User"] = relationship("User", foreign_keys=[user_id])
    decided_by: Mapped["User | None"] = relationship("User", foreign_keys=[decided_by_user_id])


class StoreAccessAuditEvent(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "store_access_audit_events"
    __table_args__ = (
        CheckConstraint(
            "action IN ('access_requested', 'access_approved', 'access_rejected', "
            "'roles_replaced', 'membership_suspended', 'membership_reactivated')",
            name="chk_store_access_audit_events_action",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    actor_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    target_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    membership_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("store_memberships.id", ondelete="SET NULL"),
        nullable=True,
    )
    access_request_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("store_access_requests.id", ondelete="SET NULL"),
        nullable=True,
    )
    action: Mapped[str] = mapped_column(
        String(50),
        nullable=False,
    )
    before_state: Mapped[dict[str, Any] | None] = mapped_column(
        JSONB,
        nullable=True,
    )
    after_state: Mapped[dict[str, Any] | None] = mapped_column(
        JSONB,
        nullable=True,
    )
    request_id: Mapped[str] = mapped_column(
        String(128),
        nullable=False,
    )
    created_at: Mapped[datetime.datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
    )
