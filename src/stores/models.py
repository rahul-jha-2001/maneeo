import uuid

from sqlalchemy import ForeignKey, String, UniqueConstraint
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin


class Store(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "stores"

    name: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
    )
    currency_code: Mapped[str] = mapped_column(
        String(3),
        default="INR",
        nullable=False,
    )

    memberships: Mapped[list["StoreMembership"]] = relationship(
        "StoreMembership",
        back_populates="store",
        cascade="all, delete-orphan",
    )


class StoreMembership(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "store_memberships"
    __table_args__ = (
        UniqueConstraint("store_id", "user_id", name="uq_store_memberships_store_user"),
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
    role: Mapped[str] = mapped_column(
        String(50),
        default="owner",
        nullable=False,
    )

    store: Mapped[Store] = relationship(
        "Store",
        back_populates="memberships",
    )
