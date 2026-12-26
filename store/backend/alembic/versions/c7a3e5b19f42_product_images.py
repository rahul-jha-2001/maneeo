"""product images

Revision ID: c7a3e5b19f42
Revises: b91f2c6d4e70
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "c7a3e5b19f42"
down_revision: str | Sequence[str] | None = "b91f2c6d4e70"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "product_images",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("store_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("product_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("content", sa.LargeBinary(), nullable=False),
        sa.Column("thumbnail", sa.LargeBinary(), nullable=False),
        sa.Column("content_type", sa.String(32), nullable=False),
        sa.Column("width", sa.Integer(), nullable=False),
        sa.Column("height", sa.Integer(), nullable=False),
        sa.Column("byte_size", sa.Integer(), nullable=False),
        sa.Column("content_sha256", sa.String(64), nullable=False),
        sa.Column("position", sa.Integer(), nullable=False),
        sa.Column(
            "created_by_user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["product_id", "store_id"],
            ["products.id", "products.store_id"],
            ondelete="CASCADE",
            name="fk_product_images_product_store",
        ),
        sa.UniqueConstraint(
            "product_id", "content_sha256", name="uq_product_images_product_sha"
        ),
        sa.UniqueConstraint(
            "product_id",
            "position",
            name="uq_product_images_product_position",
            deferrable=True,
            initially="DEFERRED",
        ),
        sa.CheckConstraint(
            "position >= 0 AND position < 5", name="chk_product_images_position_range"
        ),
        sa.CheckConstraint(
            "byte_size > 0 AND byte_size <= 524288", name="chk_product_images_byte_size"
        ),
    )
    op.create_index("ix_product_images_product_id", "product_images", ["product_id"])


def downgrade() -> None:
    op.drop_index("ix_product_images_product_id", table_name="product_images")
    op.drop_table("product_images")
