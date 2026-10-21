"""receipt pricing and hsn

Revision ID: c3d4e5f60718
Revises: 09a00934323c
Create Date: 2026-10-21
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "c3d4e5f60718"
down_revision: str | Sequence[str] | None = "09a00934323c"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("products", sa.Column("hsn_code", sa.String(length=16), nullable=True))
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_selling_price_paise", sa.Integer(), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_selling_price_basis_base_quantity", sa.Integer(), nullable=True),
    )
    op.add_column(
        "inventory_ledger_entries",
        sa.Column("receipt_primary_selling_option_id", sa.UUID(), nullable=True),
    )
    op.create_check_constraint(
        "chk_inventory_ledger_receipt_selling_price_non_negative",
        "inventory_ledger_entries",
        "receipt_selling_price_paise IS NULL OR receipt_selling_price_paise >= 0",
    )
    op.create_check_constraint(
        "chk_inventory_ledger_receipt_selling_price_basis_positive",
        "inventory_ledger_entries",
        "receipt_selling_price_basis_base_quantity IS NULL "
        "OR receipt_selling_price_basis_base_quantity > 0",
    )
    op.create_foreign_key(
        "fk_inventory_ledger_receipt_primary_selling_option",
        "inventory_ledger_entries",
        "selling_options",
        ["receipt_primary_selling_option_id"],
        ["id"],
        ondelete="SET NULL",
    )
    op.create_index(
        "ix_inventory_ledger_entries_receipt_primary_selling_option_id",
        "inventory_ledger_entries",
        ["receipt_primary_selling_option_id"],
    )


def downgrade() -> None:
    op.drop_index(
        "ix_inventory_ledger_entries_receipt_primary_selling_option_id",
        table_name="inventory_ledger_entries",
    )
    op.drop_constraint(
        "fk_inventory_ledger_receipt_primary_selling_option",
        "inventory_ledger_entries",
        type_="foreignkey",
    )
    op.drop_constraint(
        "chk_inventory_ledger_receipt_selling_price_basis_positive",
        "inventory_ledger_entries",
        type_="check",
    )
    op.drop_constraint(
        "chk_inventory_ledger_receipt_selling_price_non_negative",
        "inventory_ledger_entries",
        type_="check",
    )
    op.drop_column("inventory_ledger_entries", "receipt_primary_selling_option_id")
    op.drop_column(
        "inventory_ledger_entries", "receipt_selling_price_basis_base_quantity"
    )
    op.drop_column("inventory_ledger_entries", "receipt_selling_price_paise")
    op.drop_column("products", "hsn_code")
