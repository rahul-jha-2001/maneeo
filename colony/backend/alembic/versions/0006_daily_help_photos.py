"""Photos of daily help

Revision ID: 0006_daily_help_photos
Revises: 0005_billing
"""

from alembic import op

revision = "0006_daily_help_photos"
down_revision = "0005_billing"
branch_labels = None
depends_on = None

NAME = "ck_files_purpose"
BEFORE = "purpose IN ('visitor', 'request', 'notice', 'chat', 'expense')"
AFTER = "purpose IN ('visitor', 'request', 'notice', 'chat', 'expense', 'daily_help')"


def upgrade() -> None:
    op.drop_constraint(op.f(NAME), "files", schema="colony")
    op.create_check_constraint(op.f(NAME), "files", AFTER, schema="colony")


def downgrade() -> None:
    op.drop_constraint(op.f(NAME), "files", schema="colony")
    op.create_check_constraint(op.f(NAME), "files", BEFORE, schema="colony")
