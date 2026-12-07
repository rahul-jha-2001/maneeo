"""add store stock policy

Revision ID: 7b3e9a1c4d2f
Revises: a4b5c6d7e8f9
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "7b3e9a1c4d2f"
down_revision: str | Sequence[str] | None = "a4b5c6d7e8f9"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "stores",
        sa.Column(
            "stock_policy",
            sa.String(length=10),
            nullable=False,
            server_default="warn",
        ),
    )
    op.create_check_constraint(
        "chk_stores_stock_policy",
        "stores",
        "stock_policy IN ('allow', 'warn', 'block')",
    )


def downgrade() -> None:
    op.drop_constraint("chk_stores_stock_policy", "stores", type_="check")
    op.drop_column("stores", "stock_policy")
