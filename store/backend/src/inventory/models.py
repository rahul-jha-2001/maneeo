import uuid
from datetime import datetime
from decimal import Decimal

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, Integer, Numeric, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin, utc_now


class InventoryLedgerEntry(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "inventory_ledger_entries"
    __table_args__ = (
        Index(
            "uq_ledger_store_idempotency",
            "store_id",
            "idempotency_key",
            unique=True,
            postgresql_where=(mapped_column("idempotency_key").is_not(None)),
        ),
        CheckConstraint(
            "receipt_kind IS NULL OR receipt_kind IN ('pack', 'custom')",
            name="chk_inventory_ledger_receipt_kind",
        ),
        CheckConstraint(
            "type <> 'sale' OR (delta_base_quantity < 0 AND bill_id IS NOT NULL)",
            name="chk_inventory_ledger_sale_shape",
        ),
        CheckConstraint(
            "receipt_selling_price_paise IS NULL OR receipt_selling_price_paise >= 0",
            name="chk_inventory_ledger_receipt_selling_price_non_negative",
        ),
        CheckConstraint(
            "receipt_selling_price_basis_base_quantity IS NULL "
            "OR receipt_selling_price_basis_base_quantity > 0",
            name="chk_inventory_ledger_receipt_selling_price_basis_positive",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("products.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    delta_base_quantity: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    type: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
    )
    reason: Mapped[str | None] = mapped_column(
        String(255),
        nullable=True,
    )
    bill_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("bills.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    actor_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    idempotency_key: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        nullable=True,
        index=True,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )
    receipt_kind: Mapped[str | None] = mapped_column(
        String(20),
        nullable=True,
    )
    receipt_selling_option_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("selling_options.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    receipt_input_quantity: Mapped[Decimal | None] = mapped_column(
        Numeric(18, 6),
        nullable=True,
    )
    receipt_input_unit: Mapped[str | None] = mapped_column(
        String(20),
        nullable=True,
    )
    receipt_unit_label: Mapped[str | None] = mapped_column(
        String(255),
        nullable=True,
    )
    receipt_unit_base_quantity: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    receipt_total_cost_paise: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    receipt_selling_price_paise: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    receipt_selling_price_basis_base_quantity: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    receipt_primary_selling_option_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("selling_options.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
