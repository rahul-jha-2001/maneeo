import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    String,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.customers.models import Customer
from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, VersionMixin, utc_now

ORDER_STATUSES = (
    "placed",
    "accepted",
    "declined",
    "cancelled",
    "packed",
    "out_for_delivery",
    "ready_for_pickup",
    "completed",
    "returned",
)
FULFILMENTS = ("pickup", "delivery")
PAYMENT_METHODS = ("cod",)
SELLING_OPTION_KINDS = ("measured", "fixed")
PRODUCT_BASE_UNITS = ("piece", "gram", "millilitre")
CONFIRMED_BY_VALUES = ("scan", "photo", "manual")


def _sql_in(column: str, values: tuple[str, ...]) -> str:
    rendered = ", ".join(f"'{value}'" for value in values)
    return f"{column} IN ({rendered})"


class Order(Base, UUIDPrimaryKeyMixin, TimestampMixin, VersionMixin):
    __tablename__ = "orders"
    whatsapp_connection_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True))
    __table_args__ = (
        ForeignKeyConstraint(
            ["whatsapp_connection_id", "store_id"],
            ["store_whatsapp_connections.id", "store_whatsapp_connections.store_id"],
            name="fk_orders_whatsapp_store",
        ),
        Index("uq_orders_store_number", "store_id", "number", unique=True),
        Index("uq_orders_bill_id", "bill_id", unique=True),
        Index("ix_orders_store_status_created_at", "store_id", "status", "created_at"),
        CheckConstraint(_sql_in("status", ORDER_STATUSES), name="chk_orders_status"),
        CheckConstraint(_sql_in("fulfilment", FULFILMENTS), name="chk_orders_fulfilment"),
        CheckConstraint(
            "fulfilment != 'delivery' OR delivery_address IS NOT NULL",
            name="chk_orders_delivery_address",
        ),
        CheckConstraint(
            _sql_in("payment_method", PAYMENT_METHODS),
            name="chk_orders_payment_method",
        ),
        CheckConstraint(
            "placed_total_paise >= 0",
            name="chk_orders_placed_total_paise_non_negative",
        ),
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
    customer_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("customers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    conversation_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        nullable=True,
    )
    status: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
        default="placed",
    )
    fulfilment: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
    )
    delivery_address: Mapped[str | None] = mapped_column(
        String(500),
        nullable=True,
    )
    payment_method: Mapped[str] = mapped_column(
        String(10),
        nullable=False,
        default="cod",
    )
    placed_total_paise: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
        default=0,
    )
    bill_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("bills.id", ondelete="RESTRICT"),
        nullable=True,
    )
    status_reason: Mapped[str | None] = mapped_column(
        String(500),
        nullable=True,
    )

    lines: Mapped[list["OrderLine"]] = relationship(
        "OrderLine",
        back_populates="order",
        cascade="all, delete-orphan",
        order_by="OrderLine.position",
        lazy="selectin",
    )
    events: Mapped[list["OrderEvent"]] = relationship(
        "OrderEvent",
        back_populates="order",
        cascade="all, delete-orphan",
        order_by="OrderEvent.created_at",
        lazy="selectin",
    )
    customer: Mapped[Customer] = relationship("Customer", lazy="selectin")


class OrderLine(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "order_lines"
    __table_args__ = (
        Index("ix_order_lines_store_product", "store_id", "product_id"),
        Index("ix_order_lines_order_id", "order_id"),
        CheckConstraint(
            "base_units_per_input_unit > 0",
            name="chk_order_lines_base_units_per_input_unit_pos",
        ),
        CheckConstraint("base_quantity > 0", name="chk_order_lines_base_quantity_pos"),
        CheckConstraint(
            "unit_price_paise >= 0",
            name="chk_order_lines_unit_price_paise_non_negative",
        ),
        CheckConstraint(
            "priced_base_quantity > 0",
            name="chk_order_lines_priced_base_quantity_pos",
        ),
        CheckConstraint(
            "line_total_paise >= 0",
            name="chk_order_lines_line_total_paise_non_negative",
        ),
        CheckConstraint(
            _sql_in("selling_option_kind", SELLING_OPTION_KINDS),
            name="chk_order_lines_kind",
        ),
        CheckConstraint(
            _sql_in("product_base_unit", PRODUCT_BASE_UNITS),
            name="chk_order_lines_base_unit",
        ),
        CheckConstraint(
            "confirmed_by IS NULL OR " + _sql_in("confirmed_by", CONFIRMED_BY_VALUES),
            name="chk_order_lines_confirmed_by",
        ),
        CheckConstraint(
            "packed_base_quantity IS NULL OR packed_base_quantity >= 0",
            name="chk_order_lines_packed_non_negative",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
    )
    order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("orders.id", ondelete="CASCADE"),
        nullable=False,
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("products.id", ondelete="RESTRICT"),
        nullable=False,
    )
    selling_option_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("selling_options.id", ondelete="RESTRICT"),
        nullable=False,
    )
    product_name: Mapped[str] = mapped_column(String(255), nullable=False)
    selling_option_label: Mapped[str] = mapped_column(String(100), nullable=False)
    selling_option_kind: Mapped[str] = mapped_column(String(20), nullable=False)
    product_base_unit: Mapped[str] = mapped_column(String(20), nullable=False)
    base_units_per_input_unit: Mapped[int] = mapped_column(Integer, nullable=False)
    base_quantity: Mapped[int] = mapped_column(Integer, nullable=False)
    unit_price_paise: Mapped[int] = mapped_column(Integer, nullable=False)
    priced_base_quantity: Mapped[int] = mapped_column(Integer, nullable=False)
    line_total_paise: Mapped[int] = mapped_column(Integer, nullable=False)
    packed_base_quantity: Mapped[int | None] = mapped_column(Integer, nullable=True)
    confirmed_by: Mapped[str | None] = mapped_column(String(10), nullable=True)
    position: Mapped[int] = mapped_column(Integer, nullable=False, default=0)

    order: Mapped[Order] = relationship("Order", back_populates="lines")


class OrderEvent(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "order_events"
    __table_args__ = (Index("ix_order_events_order_id_created_at", "order_id", "created_at"),)

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
    )
    order_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("orders.id", ondelete="CASCADE"),
        nullable=False,
    )
    from_status: Mapped[str | None] = mapped_column(String(20), nullable=True)
    to_status: Mapped[str] = mapped_column(String(20), nullable=False)
    action: Mapped[str] = mapped_column(String(20), nullable=False)
    actor_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    remark: Mapped[str | None] = mapped_column(String(500), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )

    order: Mapped[Order] = relationship("Order", back_populates="events")
