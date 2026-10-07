import uuid
from datetime import datetime

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, Integer, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, VersionMixin, utc_now


class Bill(Base, UUIDPrimaryKeyMixin, TimestampMixin, VersionMixin):
    __tablename__ = "bills"
    __table_args__ = (
        Index("uq_bills_store_number", "store_id", "number", unique=True),
        Index("ix_bills_store_status", "store_id", "status"),
        CheckConstraint("status IN ('draft', 'completed', 'cancelled')", name="chk_bills_status"),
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

    lines: Mapped[list["BillLine"]] = relationship(
        "BillLine",
        back_populates="bill",
        cascade="all, delete-orphan",
        order_by="BillLine.created_at",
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
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )

    bill: Mapped["Bill"] = relationship("Bill", back_populates="lines")
