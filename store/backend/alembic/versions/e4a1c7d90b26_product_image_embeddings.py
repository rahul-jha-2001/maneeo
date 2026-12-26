"""product image embeddings

Revision ID: e4a1c7d90b26
Revises: c7a3e5b19f42
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "e4a1c7d90b26"
down_revision: str | Sequence[str] | None = "c7a3e5b19f42"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("product_images", sa.Column("embedding", sa.LargeBinary(), nullable=True))
    op.add_column("product_images", sa.Column("embedding_model", sa.String(64), nullable=True))


def downgrade() -> None:
    op.drop_column("product_images", "embedding_model")
    op.drop_column("product_images", "embedding")
