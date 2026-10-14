"""bill_line_cost_snapshots

Revision ID: b91f2c6d4e70
Revises: a3f5c7d9e1b2
Create Date: 2026-10-14 10:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "b91f2c6d4e70"
down_revision: str | Sequence[str] | None = "a3f5c7d9e1b2"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("bill_lines", sa.Column("cost_price_paise", sa.Integer(), nullable=True))
    op.add_column("bill_lines", sa.Column("cost_basis_base_quantity", sa.Integer(), nullable=True))
    op.add_column("bill_lines", sa.Column("line_cost_total_paise", sa.Integer(), nullable=True))
    op.create_check_constraint(
        "chk_bill_lines_cost_price_non_negative",
        "bill_lines",
        "cost_price_paise IS NULL OR cost_price_paise >= 0",
    )
    op.create_check_constraint(
        "chk_bill_lines_cost_basis_positive",
        "bill_lines",
        "cost_basis_base_quantity IS NULL OR cost_basis_base_quantity > 0",
    )
    op.create_check_constraint(
        "chk_bill_lines_line_cost_total_non_negative",
        "bill_lines",
        "line_cost_total_paise IS NULL OR line_cost_total_paise >= 0",
    )
    op.create_check_constraint(
        "chk_bill_lines_cost_fields_all_or_none",
        "bill_lines",
        "(cost_price_paise IS NULL AND cost_basis_base_quantity IS NULL AND line_cost_total_paise IS NULL) OR "
        "(cost_price_paise IS NOT NULL AND cost_basis_base_quantity IS NOT NULL AND line_cost_total_paise IS NOT NULL)",
    )


def downgrade() -> None:
    op.drop_constraint("chk_bill_lines_cost_fields_all_or_none", "bill_lines", type_="check")
    op.drop_constraint("chk_bill_lines_line_cost_total_non_negative", "bill_lines", type_="check")
    op.drop_constraint("chk_bill_lines_cost_basis_positive", "bill_lines", type_="check")
    op.drop_constraint("chk_bill_lines_cost_price_non_negative", "bill_lines", type_="check")
    op.drop_column("bill_lines", "line_cost_total_paise")
    op.drop_column("bill_lines", "cost_basis_base_quantity")
    op.drop_column("bill_lines", "cost_price_paise")
