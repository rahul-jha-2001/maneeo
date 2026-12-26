"""ledger_receipt_fields

Revision ID: 0445a6fc9868
Revises: 68c74bfa8f83
Create Date: 2026-10-12 17:08:14.283120

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0445a6fc9868"
down_revision: str | Sequence[str] | None = "68c74bfa8f83"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_kind", sa.String(length=20), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_selling_option_id", sa.UUID(), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_input_quantity", sa.Numeric(precision=18, scale=6), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_input_unit", sa.String(length=20), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_unit_label", sa.String(length=255), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_unit_base_quantity", sa.Integer(), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_total_cost_paise", sa.Integer(), nullable=True),
    )

    op.create_check_constraint(
        "chk_inventory_ledger_receipt_kind",
        "inventory_ledger_entries",
        "receipt_kind IS NULL OR receipt_kind IN ('pack', 'custom')",
    )
    op.create_foreign_key(
        "fk_ledger_entries_selling_option",
        "inventory_ledger_entries",
        "selling_options",
        ["receipt_selling_option_id"],
        ["id"],
        ondelete="SET NULL",
    )
    op.create_index(
        "ix_inventory_ledger_entries_receipt_selling_option_id",
        "inventory_ledger_entries",
        ["receipt_selling_option_id"],
    )


def downgrade() -> None:
    op.drop_index(
        "ix_inventory_ledger_entries_receipt_selling_option_id",
        table_name="inventory_ledger_entries",
    )
    op.drop_constraint(
        "fk_ledger_entries_selling_option",
        "inventory_ledger_entries",
        type_="foreignkey",
    )
    op.drop_constraint(
        "chk_inventory_ledger_receipt_kind",
        "inventory_ledger_entries",
        type_="check",
    )
    op.drop_column("inventory_ledger_entries", "receipt_total_cost_paise")
    op.drop_column("inventory_ledger_entries", "receipt_unit_base_quantity")
    op.drop_column("inventory_ledger_entries", "receipt_unit_label")
    op.drop_column("inventory_ledger_entries", "receipt_input_unit")
    op.drop_column("inventory_ledger_entries", "receipt_input_quantity")
    op.drop_column("inventory_ledger_entries", "receipt_selling_option_id")
    op.drop_column("inventory_ledger_entries", "receipt_kind")
