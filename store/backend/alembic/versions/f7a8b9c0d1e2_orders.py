"""orders: order tables, awaiting_payment bills, order permissions

Revision ID: f7a8b9c0d1e2
Revises: c3d4e5f60718
Create Date: 2026-11-03
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "f7a8b9c0d1e2"
down_revision: str | Sequence[str] | None = "c3d4e5f60718"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

ORDER_PERMISSIONS: list[tuple[str, str]] = [
    ("orders.read", "View orders and their lines and events"),
    (
        "orders.manage",
        "Accept, decline, cancel, hand over, pay, and return orders",
    ),
    ("orders.pack", "Pack order lines with scanned, photographed or manual quantities"),
]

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


def upgrade() -> None:
    op.create_table(
        "orders",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("number", sa.Integer(), nullable=False),
        sa.Column("customer_id", sa.UUID(), nullable=False),
        sa.Column("conversation_id", sa.UUID(), nullable=True),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("fulfilment", sa.String(length=10), nullable=False),
        sa.Column("delivery_address", sa.String(length=500), nullable=True),
        sa.Column("payment_method", sa.String(length=10), nullable=False),
        sa.Column("placed_total_paise", sa.Integer(), nullable=False),
        sa.Column("bill_id", sa.UUID(), nullable=True),
        sa.Column("status_reason", sa.String(length=500), nullable=True),
        sa.Column("version", sa.Integer(), nullable=False),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(_sql_in("status", ORDER_STATUSES), name="chk_orders_status"),
        sa.CheckConstraint(_sql_in("fulfilment", FULFILMENTS), name="chk_orders_fulfilment"),
        sa.CheckConstraint(
            "fulfilment != 'delivery' OR delivery_address IS NOT NULL",
            name="chk_orders_delivery_address",
        ),
        sa.CheckConstraint(
            _sql_in("payment_method", PAYMENT_METHODS),
            name="chk_orders_payment_method",
        ),
        sa.CheckConstraint(
            "placed_total_paise >= 0",
            name="chk_orders_placed_total_paise_non_negative",
        ),
        sa.ForeignKeyConstraint(["bill_id"], ["bills.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["customer_id"], ["customers.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(op.f("ix_orders_store_id"), "orders", ["store_id"], unique=False)
    op.create_index(op.f("ix_orders_customer_id"), "orders", ["customer_id"], unique=False)
    op.create_index("uq_orders_store_number", "orders", ["store_id", "number"], unique=True)
    op.create_index("uq_orders_bill_id", "orders", ["bill_id"], unique=True)
    op.create_index(
        "ix_orders_store_status_created_at",
        "orders",
        ["store_id", "status", "created_at"],
        unique=False,
    )

    op.create_table(
        "order_lines",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("order_id", sa.UUID(), nullable=False),
        sa.Column("product_id", sa.UUID(), nullable=False),
        sa.Column("selling_option_id", sa.UUID(), nullable=False),
        sa.Column("product_name", sa.String(length=255), nullable=False),
        sa.Column("selling_option_label", sa.String(length=100), nullable=False),
        sa.Column("selling_option_kind", sa.String(length=20), nullable=False),
        sa.Column("product_base_unit", sa.String(length=20), nullable=False),
        sa.Column("base_units_per_input_unit", sa.Integer(), nullable=False),
        sa.Column("base_quantity", sa.Integer(), nullable=False),
        sa.Column("unit_price_paise", sa.Integer(), nullable=False),
        sa.Column("priced_base_quantity", sa.Integer(), nullable=False),
        sa.Column("line_total_paise", sa.Integer(), nullable=False),
        sa.Column("packed_base_quantity", sa.Integer(), nullable=True),
        sa.Column("confirmed_by", sa.String(length=10), nullable=True),
        sa.Column("position", sa.Integer(), nullable=False),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.CheckConstraint(
            "base_units_per_input_unit > 0",
            name="chk_order_lines_base_units_per_input_unit_pos",
        ),
        sa.CheckConstraint("base_quantity > 0", name="chk_order_lines_base_quantity_pos"),
        sa.CheckConstraint(
            "unit_price_paise >= 0",
            name="chk_order_lines_unit_price_paise_non_negative",
        ),
        sa.CheckConstraint(
            "priced_base_quantity > 0",
            name="chk_order_lines_priced_base_quantity_pos",
        ),
        sa.CheckConstraint(
            "line_total_paise >= 0",
            name="chk_order_lines_line_total_paise_non_negative",
        ),
        sa.CheckConstraint(
            _sql_in("selling_option_kind", SELLING_OPTION_KINDS),
            name="chk_order_lines_kind",
        ),
        sa.CheckConstraint(
            _sql_in("product_base_unit", PRODUCT_BASE_UNITS),
            name="chk_order_lines_base_unit",
        ),
        sa.CheckConstraint(
            "confirmed_by IS NULL OR " + _sql_in("confirmed_by", CONFIRMED_BY_VALUES),
            name="chk_order_lines_confirmed_by",
        ),
        sa.CheckConstraint(
            "packed_base_quantity IS NULL OR packed_base_quantity >= 0",
            name="chk_order_lines_packed_non_negative",
        ),
        sa.ForeignKeyConstraint(["order_id"], ["orders.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["product_id"], ["products.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(
            ["selling_option_id"],
            ["selling_options.id"],
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_order_lines_store_product",
        "order_lines",
        ["store_id", "product_id"],
        unique=False,
    )
    op.create_index("ix_order_lines_order_id", "order_lines", ["order_id"], unique=False)

    op.create_table(
        "order_events",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("order_id", sa.UUID(), nullable=False),
        sa.Column("from_status", sa.String(length=20), nullable=True),
        sa.Column("to_status", sa.String(length=20), nullable=False),
        sa.Column("action", sa.String(length=20), nullable=False),
        sa.Column("actor_user_id", sa.UUID(), nullable=True),
        sa.Column("remark", sa.String(length=500), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.ForeignKeyConstraint(["actor_user_id"], ["users.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["order_id"], ["orders.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_order_events_order_id_created_at",
        "order_events",
        ["order_id", "created_at"],
        unique=False,
    )

    op.drop_constraint("chk_bills_status", "bills", type_="check")
    op.create_check_constraint(
        "chk_bills_status",
        "bills",
        "status IN ('draft', 'awaiting_payment', 'completed', 'cancelled')",
    )

    connection = op.get_bind()
    for code, description in ORDER_PERMISSIONS:
        connection.execute(
            sa.text("INSERT INTO permissions (code, description) VALUES (:code, :desc)"),
            {"code": code, "desc": description},
        )
    for code, _ in ORDER_PERMISSIONS:
        connection.execute(
            sa.text(
                "INSERT INTO role_permissions (role_id, permission_code) "
                "SELECT id, :code FROM roles WHERE code = 'cashier'"
            ),
            {"code": code},
        )


def downgrade() -> None:
    connection = op.get_bind()
    connection.execute(
        sa.text(
            """
            DO $$
            BEGIN
                IF EXISTS (SELECT 1 FROM orders LIMIT 1) THEN
                    RAISE EXCEPTION 'Cannot downgrade: orders contains data';
                END IF;
                IF EXISTS (SELECT 1 FROM bills WHERE status = 'awaiting_payment' LIMIT 1) THEN
                    RAISE EXCEPTION 'Cannot downgrade: bills contains awaiting_payment data';
                END IF;
            END $$;
            """
        )
    )

    connection.execute(
        sa.text("DELETE FROM role_permissions WHERE permission_code LIKE 'orders.%'")
    )
    connection.execute(sa.text("DELETE FROM permissions WHERE code LIKE 'orders.%'"))

    op.drop_constraint("chk_bills_status", "bills", type_="check")
    op.create_check_constraint(
        "chk_bills_status",
        "bills",
        "status IN ('draft', 'completed', 'cancelled')",
    )

    op.drop_index("ix_order_events_order_id_created_at", table_name="order_events")
    op.drop_table("order_events")
    op.drop_index("ix_order_lines_order_id", table_name="order_lines")
    op.drop_index("ix_order_lines_store_product", table_name="order_lines")
    op.drop_table("order_lines")
    op.drop_index("ix_orders_store_status_created_at", table_name="orders")
    op.drop_index("uq_orders_bill_id", table_name="orders")
    op.drop_index("uq_orders_store_number", table_name="orders")
    op.drop_index(op.f("ix_orders_customer_id"), table_name="orders")
    op.drop_index(op.f("ix_orders_store_id"), table_name="orders")
    op.drop_table("orders")
