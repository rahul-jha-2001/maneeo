"""Create pharma schema

Revision ID: 0001_pharma_schema
Revises:
Create Date: 2026-12-18 00:00:00.000000

"""

from collections.abc import Sequence

from alembic import op

revision: str = "0001_pharma_schema"
down_revision: str | Sequence[str] | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute("CREATE SCHEMA IF NOT EXISTS pharma")


def downgrade() -> None:
    pass
