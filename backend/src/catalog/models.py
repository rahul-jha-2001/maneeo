import uuid

from sqlalchemy import Boolean, CheckConstraint, ForeignKey, Index, Integer, String, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin, VersionMixin


class Product(Base, UUIDPrimaryKeyMixin, TimestampMixin, VersionMixin):
    __tablename__ = "products"
    __table_args__ = (
        Index(
            "ix_products_store_barcode",
            "store_id",
            "barcode",
            unique=True,
            postgresql_where=(mapped_column("barcode").is_not(None)),
        ),
        CheckConstraint("cost_price_paise >= 0", name="chk_products_cost_price_paise_non_negative"),
        CheckConstraint(
            "default_selling_price_paise >= 0",
            name="chk_products_selling_price_paise_non_negative",
        ),
        CheckConstraint("stock_base_quantity >= 0", name="chk_products_stock_non_negative"),
        CheckConstraint(
            "cost_basis_base_quantity IS NULL OR cost_basis_base_quantity > 0",
            name="chk_products_cost_basis_positive",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    barcode: Mapped[str | None] = mapped_column(
        String(64),
        nullable=True,
        index=True,
    )
    name: Mapped[str] = mapped_column(
        String(255),
        nullable=False,
        index=True,
    )
    image_key: Mapped[str | None] = mapped_column(
        String(255),
        nullable=True,
    )
    category: Mapped[str | None] = mapped_column(
        String(100),
        nullable=True,
    )
    cost_price_paise: Mapped[int] = mapped_column(
        Integer,
        default=0,
        nullable=False,
    )
    cost_basis_base_quantity: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )
    default_selling_price_paise: Mapped[int] = mapped_column(
        Integer,
        default=0,
        nullable=False,
    )
    base_unit: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
    )
    stock_base_quantity: Mapped[int] = mapped_column(
        Integer,
        default=0,
        nullable=False,
    )
    low_stock_threshold: Mapped[int | None] = mapped_column(
        Integer,
        nullable=True,
    )

    selling_options: Mapped[list["SellingOption"]] = relationship(
        "SellingOption",
        back_populates="product",
        cascade="all, delete-orphan",
        order_by="SellingOption.sort_order",
    )


class SellingOption(Base, UUIDPrimaryKeyMixin, TimestampMixin, VersionMixin):
    __tablename__ = "selling_options"
    __table_args__ = (
        CheckConstraint(
            "base_units_per_input_unit > 0",
            name="chk_selling_options_base_units_per_input_unit_positive",
        ),
        CheckConstraint("price_paise >= 0", name="chk_selling_options_price_paise_non_negative"),
        CheckConstraint(
            "priced_base_quantity > 0",
            name="chk_selling_options_priced_base_quantity_positive",
        ),
        CheckConstraint("kind IN ('measured', 'fixed')", name="chk_selling_options_kind"),
    )

    kind: Mapped[str] = mapped_column(String(20), nullable=False)
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default=text("true")
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    product_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("products.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    label: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
    )
    base_units_per_input_unit: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    price_paise: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    priced_base_quantity: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
    )
    sort_order: Mapped[int] = mapped_column(
        Integer,
        default=0,
        nullable=False,
    )

    product: Mapped[Product] = relationship(
        "Product",
        back_populates="selling_options",
    )
