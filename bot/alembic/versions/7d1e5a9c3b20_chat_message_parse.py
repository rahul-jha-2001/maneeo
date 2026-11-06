"""chat message parse

Revision ID: 7d1e5a9c3b20
Revises: 52c6b555bd41
Create Date: 2026-11-06 12:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "7d1e5a9c3b20"
down_revision: str | Sequence[str] | None = "52c6b555bd41"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """An incoming message's parses (nullable: taps and older rows have none)."""
    op.add_column(
        "chat_messages",
        sa.Column("parse", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("chat_messages", "parse")
