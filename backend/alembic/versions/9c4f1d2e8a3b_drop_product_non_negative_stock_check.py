"""drop product non-negative stock constraint

Revision ID: 9c4f1d2e8a3b
Revises: 7b3e9a1c4d2f
"""

from collections.abc import Sequence

from alembic import op

revision: str = "9c4f1d2e8a3b"
down_revision: str | Sequence[str] | None = "7b3e9a1c4d2f"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.drop_constraint("chk_products_stock_non_negative", "products", type_="check")


def downgrade() -> None:
    # Fails while any product has stock_base_quantity < 0; that is intended.
    op.create_check_constraint(
        "chk_products_stock_non_negative",
        "products",
        "stock_base_quantity >= 0",
    )
