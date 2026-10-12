"""protect_inventory_ledger_history

Revision ID: 73c1987d2eb0
Revises: 65952068ce7b
Create Date: 2026-10-12 15:48:27.099074

"""

from collections.abc import Sequence

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "73c1987d2eb0"
down_revision: str | Sequence[str] | None = "65952068ce7b"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint(
        "inventory_ledger_entries_product_id_fkey",
        "inventory_ledger_entries",
        type_="foreignkey",
    )
    op.create_foreign_key(
        "inventory_ledger_entries_product_id_fkey",
        "inventory_ledger_entries",
        "products",
        ["product_id"],
        ["id"],
        ondelete="RESTRICT",
    )


def downgrade() -> None:
    op.drop_constraint(
        "inventory_ledger_entries_product_id_fkey",
        "inventory_ledger_entries",
        type_="foreignkey",
    )
    op.create_foreign_key(
        "inventory_ledger_entries_product_id_fkey",
        "inventory_ledger_entries",
        "products",
        ["product_id"],
        ["id"],
        ondelete="CASCADE",
    )
