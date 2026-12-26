import uuid
from datetime import datetime

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    String,
    text,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin, utc_now


class StoreBarcodeAssignment(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "store_barcode_assignments"
    __table_args__ = (
        CheckConstraint(
            "origin IN ('manual', 'catalog_import')",
            name="chk_store_barcode_assignments_origin",
        ),
        ForeignKeyConstraint(
            ["product_id", "store_id"],
            ["products.id", "products.store_id"],
            name="fk_barcode_assignments_product_store",
            ondelete="CASCADE",
        ),
        ForeignKeyConstraint(
            ["selling_option_id", "product_id", "store_id"],
            ["selling_options.id", "selling_options.product_id", "selling_options.store_id"],
            name="fk_barcode_assignments_option_product_store",
            ondelete="CASCADE",
        ),
        Index(
            "ix_store_barcode_assignments_store_id",
            "store_id",
        ),
        Index(
            "ix_store_barcode_assignments_code",
            "code",
        ),
        Index(
            "ix_store_barcode_assignments_product_id",
            "product_id",
        ),
        Index(
            "ix_store_barcode_assignments_selling_option_id",
            "selling_option_id",
        ),
        Index(
            "uq_barcode_assignments_store_code",
            "store_id",
            "code",
            unique=True,
            postgresql_where=text("is_active = true"),
        ),
        Index(
            "uq_barcode_assignments_store_product",
            "store_id",
            "product_id",
            unique=True,
            postgresql_where=text("is_active = true AND selling_option_id IS NULL"),
        ),
        Index(
            "uq_barcode_assignments_store_option",
            "store_id",
            "selling_option_id",
            unique=True,
            postgresql_where=text("is_active = true AND selling_option_id IS NOT NULL"),
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
    )
    code: Mapped[str] = mapped_column(
        String(64),
        nullable=False,
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        nullable=False,
    )
    selling_option_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        nullable=True,
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean,
        default=True,
        server_default=text("true"),
        nullable=False,
    )
    origin: Mapped[str] = mapped_column(
        String(20),
        default="manual",
        nullable=False,
    )
    catalog_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("shared_barcode_catalog_entries.id", ondelete="SET NULL"),
        nullable=True,
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )
    deactivated_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
    )
    # Why the assignment stopped being current: "changed" (replaced by a new
    # code) or "cleared". The row itself is the retained audit history.
    deactivation_reason: Mapped[str | None] = mapped_column(
        String(32),
        nullable=True,
    )
    deactivated_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
