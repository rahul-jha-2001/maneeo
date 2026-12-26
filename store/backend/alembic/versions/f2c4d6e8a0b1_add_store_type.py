"""add store type

Revision ID: f2c4d6e8a0b1
Revises: e4a1c7d90b26
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "f2c4d6e8a0b1"
down_revision: str | Sequence[str] | None = "e4a1c7d90b26"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

_ALLOWED_STORE_TYPES = (
    "'kirana_grocery', 'pharmacy', 'stationery', 'hardware', "
    "'clothing', 'electronics_mobile', 'food_beverage', 'general_retail'"
)


def upgrade() -> None:
    op.add_column(
        "stores",
        sa.Column(
            "store_type",
            sa.String(length=40),
            nullable=False,
            server_default="general_retail",
        ),
    )
    op.create_check_constraint(
        "chk_stores_store_type",
        "stores",
        f"store_type IN ({_ALLOWED_STORE_TYPES})",
    )
    op.alter_column("stores", "store_type", server_default=None)


def downgrade() -> None:
    op.drop_constraint("chk_stores_store_type", "stores", type_="check")
    op.drop_column("stores", "store_type")
