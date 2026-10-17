"""ledger_sale_shape_check

Revision ID: a1b2c3d4e5f6
Revises: f2c4d6e8a0b1
Create Date: 2026-10-17 16:40:00.000000

"""

from collections.abc import Sequence

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "a1b2c3d4e5f6"
down_revision: str | Sequence[str] | None = "f2c4d6e8a0b1"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_check_constraint(
        "chk_inventory_ledger_sale_shape",
        "inventory_ledger_entries",
        "type <> 'sale' OR (delta_base_quantity < 0 AND bill_id IS NOT NULL)",
    )


def downgrade() -> None:
    op.drop_constraint(
        "chk_inventory_ledger_sale_shape",
        "inventory_ledger_entries",
        type_="check",
    )
