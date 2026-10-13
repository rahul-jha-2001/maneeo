"""barcode_deactivation_reason

Revision ID: a3f5c7d9e1b2
Revises: 7c1d4a9e2b10
Create Date: 2026-10-13 14:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "a3f5c7d9e1b2"
down_revision: str | Sequence[str] | None = "7c1d4a9e2b10"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "store_barcode_assignments",
        sa.Column("deactivation_reason", sa.String(length=32), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("store_barcode_assignments", "deactivation_reason")
