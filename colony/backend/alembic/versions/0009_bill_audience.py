"""Monthly bills can be for some flats only

Revision ID: 0009_bill_audience
Revises: 0008_monthly_bills
"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = "0009_bill_audience"
down_revision = "0008_monthly_bills"
branch_labels = None
depends_on = None

EVERYONE = '{"scope": "all", "block_ids": [], "flat_ids": [], "excluded_flat_ids": []}'


def upgrade() -> None:
    op.add_column(
        "bill_schedules",
        sa.Column("audience", postgresql.JSONB(), nullable=False, server_default=EVERYONE),
        schema="colony",
    )
    op.alter_column("bill_schedules", "audience", server_default=None, schema="colony")


def downgrade() -> None:
    """Every monthly bill goes to all flats again."""
    op.drop_column("bill_schedules", "audience", schema="colony")
