"""households

Revision ID: 0002_households
Revises: 0001_pilot_tables
Create Date: 2026-12-27 18:15:20.700602

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0002_households'
down_revision: Union[str, Sequence[str], None] = '0001_pilot_tables'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.add_column('occupancies', sa.Column('household_of_id', sa.UUID(), nullable=True), schema='colony')
    op.create_index(op.f('ix_colony_occupancies_household_of_id'), 'occupancies', ['household_of_id'], unique=False, schema='colony')
    op.create_foreign_key('fk_occupancies_household_of_id', 'occupancies', 'occupancies', ['society_id', 'household_of_id'], ['society_id', 'id'], source_schema='colony', referent_schema='colony')
    op.create_check_constraint(
        op.f("ck_occupancies_household"),
        "occupancies",
        "relation = 'family' OR household_of_id IS NULL",
        schema="colony",
    )


def downgrade() -> None:
    raise NotImplementedError("Migrations only go forward")
