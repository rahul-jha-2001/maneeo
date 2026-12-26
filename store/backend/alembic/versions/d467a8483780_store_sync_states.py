"""store_sync_states

Revision ID: d467a8483780
Revises: a1b2c3d4e5f6
Create Date: 2026-10-17 17:05:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "d467a8483780"
down_revision: str | Sequence[str] | None = "a1b2c3d4e5f6"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Create per-store sync state and backfill one revision-1 row per store."""
    op.create_table(
        "store_sync_states",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column(
            "catalog_revision",
            sa.BigInteger(),
            server_default=sa.text("1"),
            nullable=False,
        ),
        sa.Column(
            "stock_revision",
            sa.BigInteger(),
            server_default=sa.text("1"),
            nullable=False,
        ),
        sa.Column(
            "embedding_revision",
            sa.BigInteger(),
            server_default=sa.text("1"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "catalog_revision > 0",
            name="chk_store_sync_states_catalog_revision_positive",
        ),
        sa.CheckConstraint(
            "stock_revision > 0",
            name="chk_store_sync_states_stock_revision_positive",
        ),
        sa.CheckConstraint(
            "embedding_revision > 0",
            name="chk_store_sync_states_embedding_revision_positive",
        ),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("store_id"),
    )
    op.execute(
        """
        INSERT INTO store_sync_states (store_id)
        SELECT id FROM stores
        ON CONFLICT (store_id) DO NOTHING
        """
    )


def downgrade() -> None:
    """Drop per-store sync state."""
    op.drop_table("store_sync_states")
