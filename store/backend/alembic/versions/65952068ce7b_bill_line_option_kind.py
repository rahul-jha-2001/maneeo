"""bill_line_option_kind

Revision ID: 65952068ce7b
Revises: f9b908434e1e
Create Date: 2026-10-12 15:33:14.010680

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "65952068ce7b"
down_revision: str | Sequence[str] | None = "f9b908434e1e"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("bill_lines", sa.Column("selling_option_kind", sa.String(20), nullable=True))
    op.add_column("bill_lines", sa.Column("product_base_unit", sa.String(20), nullable=True))
    op.execute("""
        UPDATE bill_lines bl
        SET selling_option_kind = so.kind
        FROM selling_options so
        WHERE so.id = bl.selling_option_id
    """)
    op.execute("""
        UPDATE bill_lines bl
        SET product_base_unit = p.base_unit
        FROM products p
        WHERE p.id = bl.product_id
    """)
    op.alter_column("bill_lines", "selling_option_kind", nullable=False)
    op.alter_column("bill_lines", "product_base_unit", nullable=False)
    op.create_check_constraint(
        "chk_bill_lines_selling_option_kind",
        "bill_lines",
        "selling_option_kind IN ('measured', 'fixed')",
    )
    op.create_check_constraint(
        "chk_bill_lines_product_base_unit",
        "bill_lines",
        "product_base_unit IN ('piece', 'gram', 'millilitre')",
    )


def downgrade() -> None:
    op.drop_constraint("chk_bill_lines_product_base_unit", "bill_lines", type_="check")
    op.drop_constraint("chk_bill_lines_selling_option_kind", "bill_lines", type_="check")
    op.drop_column("bill_lines", "product_base_unit")
    op.drop_column("bill_lines", "selling_option_kind")
