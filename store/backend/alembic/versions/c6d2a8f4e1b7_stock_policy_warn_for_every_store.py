"""Put every store on the warn stock policy

The choice between allow, warn and block is switched off for now: every store
warns the cashier and sells below zero. Checkout still honours the other two
values, so the choice can come back without another migration.

Revision ID: c6d2a8f4e1b7
Revises: b5e1f7a2c9d4
Create Date: 2026-12-31 00:00:00.000000

"""

from collections.abc import Sequence

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "c6d2a8f4e1b7"
down_revision: str | Sequence[str] | None = "b5e1f7a2c9d4"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute("UPDATE stores SET stock_policy = 'warn' WHERE stock_policy <> 'warn'")


def downgrade() -> None:
    # Each store's earlier choice is not kept, so there is nothing to restore.
    pass
