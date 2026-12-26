import uuid
from datetime import date, datetime

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.customers.models import Customer
from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, VersionMixin, utc_now


class Bill(Base, UUIDPrimaryKeyMixin, TimestampMixin, VersionMixin):
    __tablename__ = "bills"
    __table_args__ = (
        Index("uq_bills_store_number", "store_id", "number", unique=True),
        Index("ix_bills_store_status", "store_id", "status"),
        Index(
            "ix_bills_store_status_updated_id",
            "store_id",
            "status",
            text("updated_at DESC"),
            text("id DESC"),
        ),
        CheckConstraint(
            "status IN ('draft', 'awaiting_payment', 'completed', 'cancelled')",
            name="chk_bills_status",
        ),
        CheckConstraint("total_paise >= 0", name="chk_bills_total_paise_non_negative"),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    number: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    status: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
        default="draft",
    )
    display_name: Mapped[str | None] = mapped_column(
        String(80),
        nullable=True,
    )
    total_paise: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
        default=0,
    )
    creator_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    completed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
    )
    owner_device_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        nullable=True,
    )
    last_device_sequence: Mapped[int | None] = mapped_column(
        BigInteger,
        nullable=True,
    )

    lines: Mapped[list["BillLine"]] = relationship(
        "BillLine",
        back_populates="bill",
        cascade="all, delete-orphan",
        order_by="BillLine.created_at",
        lazy="selectin",
    )
    settlement: Mapped["BillSettlement | None"] = relationship(
        "BillSettlement",
        back_populates="bill",
        uselist=False,
        lazy="selectin",
    )


class BillLine(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "bill_lines"
    __table_args__ = (
        CheckConstraint(
            "base_units_per_input_unit > 0",
            name="chk_bill_lines_base_units_per_input_unit_pos",
        ),
        CheckConstraint("base_quantity > 0", name="chk_bill_lines_base_quantity_pos"),
        CheckConstraint(
            "unit_price_paise >= 0",
            name="chk_bill_lines_unit_price_paise_non_negative",
        ),
        CheckConstraint(
            "priced_base_quantity > 0",
            name="chk_bill_lines_priced_base_quantity_pos",
        ),
        CheckConstraint(
            "line_total_paise >= 0",
            name="chk_bill_lines_line_total_paise_non_negative",
        ),
        CheckConstraint(
            "selling_option_kind IN ('measured', 'fixed')",
            name="chk_bill_lines_selling_option_kind",
        ),
        CheckConstraint(
            "product_base_unit IN ('piece', 'gram', 'millilitre')",
            name="chk_bill_lines_product_base_unit",
        ),
        CheckConstraint(
            "cost_price_paise IS NULL OR cost_price_paise >= 0",
            name="chk_bill_lines_cost_price_non_negative",
        ),
        CheckConstraint(
            "cost_basis_base_quantity IS NULL OR cost_basis_base_quantity > 0",
            name="chk_bill_lines_cost_basis_positive",
        ),
        CheckConstraint(
            "line_cost_total_paise IS NULL OR line_cost_total_paise >= 0",
            name="chk_bill_lines_line_cost_total_non_negative",
        ),
        CheckConstraint(
            "("
            "cost_price_paise IS NULL AND "
            "cost_basis_base_quantity IS NULL AND "
            "line_cost_total_paise IS NULL"
            ") OR ("
            "cost_price_paise IS NOT NULL AND "
            "cost_basis_base_quantity IS NOT NULL AND "
            "line_cost_total_paise IS NOT NULL"
            ")",
            name="chk_bill_lines_cost_fields_all_or_none",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    bill_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("bills.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("products.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    product_name: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
    )
    selling_option_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("selling_options.id", ondelete="RESTRICT"),
        nullable=False,
    )
    selling_option_label: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
    )
    selling_option_kind: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
    )
    product_base_unit: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
    )
    base_units_per_input_unit: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    base_quantity: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    unit_price_paise: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    priced_base_quantity: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    line_total_paise: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    cost_price_paise: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    cost_basis_base_quantity: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    line_cost_total_paise: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )

    bill: Mapped["Bill"] = relationship("Bill", back_populates="lines")


class BillSettlement(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "bill_settlements"
    __table_args__ = (
        UniqueConstraint("bill_id", name="uq_bill_settlements_bill_id"),
        CheckConstraint(
            "amount_due_paise >= 0", name="chk_bill_settlements_amount_due_non_negative"
        ),
        CheckConstraint(
            "amount_tendered_paise >= 0", name="chk_bill_settlements_amount_tendered_non_negative"
        ),
        CheckConstraint(
            "change_due_paise >= 0", name="chk_bill_settlements_change_due_non_negative"
        ),
        CheckConstraint("method IN ('cash', 'upi', 'credit')", name="chk_bill_settlements_method"),
        CheckConstraint("status IN ('paid', 'outstanding')", name="chk_bill_settlements_status"),
        CheckConstraint(
            "method != 'cash' OR ("
            "status = 'paid' "
            "AND amount_tendered_paise >= amount_due_paise "
            "AND change_due_paise = amount_tendered_paise - amount_due_paise "
            "AND upi_confirmation IS NULL "
            "AND upi_reference IS NULL "
            "AND credit_due_date IS NULL "
            "AND note IS NULL)",
            name="chk_bill_settlements_cash_invariants",
        ),
        CheckConstraint(
            "method != 'upi' OR ("
            "status = 'paid' "
            "AND amount_tendered_paise = amount_due_paise "
            "AND change_due_paise = 0 "
            "AND upi_confirmation = 'manual' "
            "AND upi_reference IS NOT NULL "
            "AND credit_due_date IS NULL "
            "AND note IS NULL)",
            name="chk_bill_settlements_upi_invariants",
        ),
        CheckConstraint(
            "method != 'credit' OR ("
            "status = 'outstanding' "
            "AND amount_tendered_paise = 0 "
            "AND change_due_paise = 0 "
            "AND customer_id IS NOT NULL "
            "AND upi_confirmation IS NULL "
            "AND upi_reference IS NULL)",
            name="chk_bill_settlements_credit_invariants",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    bill_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("bills.id", ondelete="RESTRICT"),
        nullable=False,
        unique=True,
    )
    method: Mapped[str] = mapped_column(String(20), nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False)
    amount_due_paise: Mapped[int] = mapped_column(Integer, nullable=False)
    amount_tendered_paise: Mapped[int] = mapped_column(Integer, nullable=False)
    change_due_paise: Mapped[int] = mapped_column(Integer, nullable=False)
    customer_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="RESTRICT"),
        nullable=True,
        index=True,
    )
    upi_confirmation: Mapped[str | None] = mapped_column(String(20), nullable=True)
    upi_reference: Mapped[str | None] = mapped_column(String(100), nullable=True)
    credit_due_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    note: Mapped[str | None] = mapped_column(String(500), nullable=True)
    recorded_by_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )

    bill: Mapped["Bill"] = relationship("Bill", back_populates="settlement")
    customer: Mapped["Customer | None"] = relationship("Customer")
