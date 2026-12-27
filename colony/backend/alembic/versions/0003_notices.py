"""notices

Revision ID: 0003_notices
Revises: 0002_households
Create Date: 2026-12-27 18:43:49.609014

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0003_notices'
down_revision: Union[str, Sequence[str], None] = '0002_households'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table('notices',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('title', sa.Text(), nullable=False),
    sa.Column('body', sa.Text(), nullable=False),
    sa.Column('is_urgent', sa.Boolean(), nullable=False),
    sa.Column('created_by_user_id', sa.UUID(), nullable=False),
    sa.Column('published_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('expires_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('withdrawn_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.ForeignKeyConstraint(['created_by_user_id'], ['colony.users.id'], name=op.f('fk_notices_created_by_user_id_users')),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_notices_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_notices')),
    sa.UniqueConstraint('society_id', 'id', name=op.f('uq_notices_society_id_id')),
    schema='colony'
    )
    op.create_index('ix_notices_feed', 'notices', ['society_id', sa.literal_column('published_at DESC')], unique=False, schema='colony')
    op.create_table('notice_blocks',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('notice_id', sa.UUID(), nullable=False),
    sa.Column('block_id', sa.UUID(), nullable=False),
    sa.ForeignKeyConstraint(['society_id', 'block_id'], ['colony.blocks.society_id', 'colony.blocks.id'], name='fk_notice_blocks_block_id'),
    sa.ForeignKeyConstraint(['society_id', 'notice_id'], ['colony.notices.society_id', 'colony.notices.id'], name='fk_notice_blocks_notice_id'),
    sa.PrimaryKeyConstraint('notice_id', 'block_id', name=op.f('pk_notice_blocks')),
    schema='colony'
    )
    op.create_table('notice_files',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('notice_id', sa.UUID(), nullable=False),
    sa.Column('file_id', sa.UUID(), nullable=False),
    sa.ForeignKeyConstraint(['society_id', 'file_id'], ['colony.files.society_id', 'colony.files.id'], name='fk_notice_files_file_id'),
    sa.ForeignKeyConstraint(['society_id', 'notice_id'], ['colony.notices.society_id', 'colony.notices.id'], name='fk_notice_files_notice_id'),
    sa.PrimaryKeyConstraint('notice_id', 'file_id', name=op.f('pk_notice_files')),
    schema='colony'
    )
    op.create_table('notice_reads',
    sa.Column('notice_id', sa.UUID(), nullable=False),
    sa.Column('user_id', sa.UUID(), nullable=False),
    sa.Column('read_at', sa.DateTime(timezone=True), nullable=False),
    sa.ForeignKeyConstraint(['notice_id'], ['colony.notices.id'], name=op.f('fk_notice_reads_notice_id_notices')),
    sa.ForeignKeyConstraint(['user_id'], ['colony.users.id'], name=op.f('fk_notice_reads_user_id_users')),
    sa.PrimaryKeyConstraint('notice_id', 'user_id', name=op.f('pk_notice_reads')),
    schema='colony'
    )


def downgrade() -> None:
    raise NotImplementedError("Migrations only go forward")
