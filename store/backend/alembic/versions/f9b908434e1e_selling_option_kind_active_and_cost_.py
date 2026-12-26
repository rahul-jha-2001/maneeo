"""selling_option_kind_active_and_cost_basis

Revision ID: f9b908434e1e
Revises: f4c8a21d9b70
Create Date: 2026-10-12 14:51:17.064369

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "f9b908434e1e"
down_revision: str | Sequence[str] | None = "f4c8a21d9b70"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("selling_options", sa.Column("kind", sa.String(20), nullable=True))
    op.add_column(
        "selling_options",
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("true")),
    )
    op.add_column("products", sa.Column("cost_basis_base_quantity", sa.Integer(), nullable=True))
    op.execute("""
        UPDATE selling_options so SET kind = CASE
          WHEN p.base_unit IN ('gram', 'millilitre') AND so.id = (
              SELECT s2.id FROM selling_options s2 WHERE s2.product_id = so.product_id
              ORDER BY s2.sort_order ASC, s2.created_at ASC, s2.id ASC LIMIT 1)
          THEN 'measured' ELSE 'fixed' END
        FROM products p WHERE p.id = so.product_id
    """)
    op.alter_column("selling_options", "kind", nullable=False)
    op.create_check_constraint(
        "chk_selling_options_kind", "selling_options", "kind IN ('measured', 'fixed')"
    )
    op.create_check_constraint(
        "chk_products_cost_basis_positive",
        "products",
        "cost_basis_base_quantity IS NULL OR cost_basis_base_quantity > 0",
    )


def downgrade() -> None:
    op.drop_constraint("chk_products_cost_basis_positive", "products", type_="check")
    op.drop_column("products", "cost_basis_base_quantity")
    op.drop_constraint("chk_selling_options_kind", "selling_options", type_="check")
    op.drop_column("selling_options", "is_active")
    op.drop_column("selling_options", "kind")
