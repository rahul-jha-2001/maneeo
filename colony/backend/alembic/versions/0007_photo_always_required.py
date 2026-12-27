"""A visitor photo is always taken, so it is no longer a setting

Revision ID: 0007_photo_always_required
Revises: 0006_daily_help_photos
"""

import sqlalchemy as sa
from alembic import op

revision = "0007_photo_always_required"
down_revision = "0006_daily_help_photos"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.drop_column("societies", "visitor_photo_required", schema="colony")


def downgrade() -> None:
    op.add_column(
        "societies",
        sa.Column("visitor_photo_required", sa.Boolean(), nullable=False, server_default=sa.true()),
        schema="colony",
    )
    op.alter_column("societies", "visitor_photo_required", server_default=None, schema="colony")
