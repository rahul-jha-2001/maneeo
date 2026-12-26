"""product_lifecycle

Revision ID: 7c1d4a9e2b10
Revises: 0445a6fc9868
Create Date: 2026-10-13 10:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "7c1d4a9e2b10"
down_revision: str | Sequence[str] | None = "0445a6fc9868"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "products",
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
    )
    op.add_column(
        "products",
        sa.Column("deactivated_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column(
        "products",
        sa.Column("deactivated_by_user_id", sa.UUID(), nullable=True),
    )
    op.create_foreign_key(
        "fk_products_deactivated_by_user",
        "products",
        "users",
        ["deactivated_by_user_id"],
        ["id"],
        ondelete="SET NULL",
    )


def downgrade() -> None:
    op.drop_constraint("fk_products_deactivated_by_user", "products", type_="foreignkey")
    op.drop_column("products", "deactivated_by_user_id")
    op.drop_column("products", "deactivated_at")
    op.drop_column("products", "is_active")
