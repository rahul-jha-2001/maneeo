"""demo store metadata

Revision ID: ea21b40c92d1
Revises: c3d4e5f60718
Create Date: 2026-10-27
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "ea21b40c92d1"
down_revision: str | Sequence[str] | None = "c3d4e5f60718"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "stores",
        sa.Column(
            "is_demo",
            sa.Boolean(),
            server_default=sa.text("false"),
            nullable=False,
        ),
    )
    op.add_column(
        "stores",
        sa.Column("demo_fixture_version", sa.String(length=64), nullable=True),
    )
    op.add_column(
        "stores",
        sa.Column("demo_seed_status", sa.String(length=16), nullable=True),
    )
    op.create_check_constraint(
        "chk_stores_demo_seed_status",
        "stores",
        "demo_seed_status IS NULL OR demo_seed_status IN ('seeding', 'ready')",
    )


def downgrade() -> None:
    op.drop_constraint("chk_stores_demo_seed_status", "stores", type_="check")
    op.drop_column("stores", "demo_seed_status")
    op.drop_column("stores", "demo_fixture_version")
    op.drop_column("stores", "is_demo")
