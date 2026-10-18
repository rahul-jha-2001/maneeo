"""offline_draft_sync_corrective_bigint_fk

Corrective migration for databases that applied revision 205f678f7021
before it was edited in place. Upgrades last_device_sequence to BIGINT and
adds the store foreign key to bill_draft_operations.

Revision ID: 09a00934323c
Revises: 205f678f7021
Create Date: 2026-10-18

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "09a00934323c"
down_revision: Union[str, None] = "205f678f7021"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.alter_column(
        "bills", "last_device_sequence", type_=sa.BigInteger(), existing_type=sa.Integer()
    )
    op.execute(
        """
        DO $$
        BEGIN
            IF NOT EXISTS (
                SELECT 1 FROM information_schema.table_constraints
                WHERE constraint_name = 'fk_bill_draft_operations_store_id'
                  AND table_name = 'bill_draft_operations'
            ) THEN
                ALTER TABLE bill_draft_operations
                    ADD CONSTRAINT fk_bill_draft_operations_store_id
                    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE;
            END IF;
        END$$;
        """
    )


def downgrade() -> None:
    op.execute(
        "ALTER TABLE bill_draft_operations DROP CONSTRAINT IF EXISTS fk_bill_draft_operations_store_id"
    )
    op.alter_column(
        "bills", "last_device_sequence", type_=sa.Integer(), existing_type=sa.BigInteger()
    )
