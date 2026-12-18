import uuid
from datetime import date, datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now


class Medicine(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "medicines"
    __table_args__ = (
        UniqueConstraint("premises_id", "name_key", name="uq_medicines_premises_name_key"),
        Index(
            "uq_medicines_premises_barcode",
            "premises_id",
            "barcode",
            unique=True,
            postgresql_where=text("barcode IS NOT NULL"),
        ),
        Index("ix_medicines_premises_active", "premises_id", "is_active"),
    )

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    brand_name: Mapped[str] = mapped_column(String(255), nullable=False)
    generic_name: Mapped[str | None] = mapped_column(String(255), nullable=True)
    strength: Mapped[str | None] = mapped_column(String(128), nullable=True)
    dosage_form: Mapped[str | None] = mapped_column(String(128), nullable=True)
    manufacturer: Mapped[str | None] = mapped_column(String(255), nullable=True)
    pack_size: Mapped[str | None] = mapped_column(String(128), nullable=True)
    unit: Mapped[str | None] = mapped_column(String(64), nullable=True)
    barcode: Mapped[str | None] = mapped_column(String(128), nullable=True)
    name_key: Mapped[str] = mapped_column(Text, nullable=False)
    on_hand: Mapped[int | None] = mapped_column(Integer, nullable=True)
    mrp_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    sale_price_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    ptr_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    ptc_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    purchase_cost_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    price_effective_from: Mapped[date | None] = mapped_column(Date, nullable=True)
    price_source: Mapped[str | None] = mapped_column(String(64), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)


class StockMovement(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "stock_movements"
    __table_args__ = (
        Index("ix_stock_movements_premises_occurred", "premises_id", "occurred_at"),
        Index(
            "ix_stock_movements_premises_med_occurred",
            "premises_id",
            "medicine_id",
            "occurred_at",
        ),
    )

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    medicine_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.medicines.id", ondelete="CASCADE"),
        nullable=False,
    )
    kind: Mapped[str] = mapped_column(String(24), nullable=False)
    delta: Mapped[int] = mapped_column(Integer, nullable=False)
    resulting_on_hand: Mapped[int] = mapped_column(Integer, nullable=False)
    batch_no: Mapped[str | None] = mapped_column(String(128), nullable=True)
    expiry_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    import_job_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), nullable=True)
    actor: Mapped[str] = mapped_column(String(128), nullable=False)
    reason: Mapped[str | None] = mapped_column(Text, nullable=True)
    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )
