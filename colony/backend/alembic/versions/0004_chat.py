"""chat

Revision ID: 0004_chat
Revises: 0003_notices
Create Date: 2026-12-27 18:50:04.159763

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0004_chat'
down_revision: Union[str, Sequence[str], None] = '0003_notices'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table('user_blocks',
    sa.Column('user_id', sa.UUID(), nullable=False),
    sa.Column('blocked_user_id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint('user_id <> blocked_user_id', name=op.f('ck_user_blocks_not_self')),
    sa.ForeignKeyConstraint(['blocked_user_id'], ['colony.users.id'], name=op.f('fk_user_blocks_blocked_user_id_users')),
    sa.ForeignKeyConstraint(['user_id'], ['colony.users.id'], name=op.f('fk_user_blocks_user_id_users')),
    sa.PrimaryKeyConstraint('user_id', 'blocked_user_id', name=op.f('pk_user_blocks')),
    schema='colony'
    )
    op.create_table('chat_channels',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('kind', sa.Text(), nullable=False),
    sa.Column('block_id', sa.UUID(), nullable=True),
    sa.Column('who_can_post', sa.Text(), nullable=False),
    sa.Column('last_seq', sa.BigInteger(), nullable=False),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint("(kind = 'block') = (block_id IS NOT NULL)", name=op.f('ck_chat_channels_block')),
    sa.CheckConstraint("kind IN ('society', 'block', 'secretaries', 'staff')", name=op.f('ck_chat_channels_kind')),
    sa.CheckConstraint("who_can_post IN ('everyone', 'moderators')", name=op.f('ck_chat_channels_who_can_post')),
    sa.ForeignKeyConstraint(['society_id', 'block_id'], ['colony.blocks.society_id', 'colony.blocks.id'], name='fk_chat_channels_block_id'),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_chat_channels_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_chat_channels')),
    sa.UniqueConstraint('society_id', 'id', name=op.f('uq_chat_channels_society_id_id')),
    schema='colony'
    )
    op.create_index('uq_chat_channels_kind', 'chat_channels', ['society_id', 'kind', 'block_id'], unique=True, schema='colony', postgresql_nulls_not_distinct=True)
    op.create_table('chat_members',
    sa.Column('channel_id', sa.UUID(), nullable=False),
    sa.Column('user_id', sa.UUID(), nullable=False),
    sa.Column('last_read_seq', sa.BigInteger(), nullable=False),
    sa.Column('is_muted', sa.Boolean(), nullable=False),
    sa.Column('silenced_until', sa.DateTime(timezone=True), nullable=True),
    sa.ForeignKeyConstraint(['channel_id'], ['colony.chat_channels.id'], name=op.f('fk_chat_members_channel_id_chat_channels')),
    sa.ForeignKeyConstraint(['user_id'], ['colony.users.id'], name=op.f('fk_chat_members_user_id_users')),
    sa.PrimaryKeyConstraint('channel_id', 'user_id', name=op.f('pk_chat_members')),
    schema='colony'
    )
    op.create_table('chat_messages',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('channel_id', sa.UUID(), nullable=False),
    sa.Column('seq', sa.BigInteger(), nullable=False),
    sa.Column('sender_user_id', sa.UUID(), nullable=False),
    sa.Column('body', sa.Text(), nullable=True),
    sa.Column('file_id', sa.UUID(), nullable=True),
    sa.Column('reply_to_id', sa.UUID(), nullable=True),
    sa.Column('service_request_id', sa.UUID(), nullable=True),
    sa.Column('removed_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('removed_by_user_id', sa.UUID(), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint('body IS NOT NULL OR file_id IS NOT NULL OR removed_at IS NOT NULL', name=op.f('ck_chat_messages_content')),
    sa.CheckConstraint('length(body) <= 4000', name=op.f('ck_chat_messages_length')),
    sa.ForeignKeyConstraint(['removed_by_user_id'], ['colony.users.id'], name=op.f('fk_chat_messages_removed_by_user_id_users')),
    sa.ForeignKeyConstraint(['reply_to_id'], ['colony.chat_messages.id'], name=op.f('fk_chat_messages_reply_to_id_chat_messages')),
    sa.ForeignKeyConstraint(['sender_user_id'], ['colony.users.id'], name=op.f('fk_chat_messages_sender_user_id_users')),
    sa.ForeignKeyConstraint(['society_id', 'channel_id'], ['colony.chat_channels.society_id', 'colony.chat_channels.id'], name='fk_chat_messages_channel_id'),
    sa.ForeignKeyConstraint(['society_id', 'file_id'], ['colony.files.society_id', 'colony.files.id'], name='fk_chat_messages_file_id'),
    sa.ForeignKeyConstraint(['society_id', 'service_request_id'], ['colony.service_requests.society_id', 'colony.service_requests.id'], name='fk_chat_messages_service_request_id'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_chat_messages')),
    sa.UniqueConstraint('channel_id', 'seq', name=op.f('uq_chat_messages_channel_id_seq')),
    schema='colony'
    )
    op.create_index('ix_chat_messages_sender', 'chat_messages', ['sender_user_id', sa.literal_column('created_at DESC')], unique=False, schema='colony')
    op.create_table('chat_reports',
    sa.Column('message_id', sa.UUID(), nullable=False),
    sa.Column('reported_by_user_id', sa.UUID(), nullable=False),
    sa.Column('reason', sa.Text(), nullable=False),
    sa.Column('resolution', sa.Text(), nullable=True),
    sa.Column('resolved_by_user_id', sa.UUID(), nullable=True),
    sa.Column('resolved_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint("resolution IN ('removed', 'kept')", name=op.f('ck_chat_reports_resolution')),
    sa.ForeignKeyConstraint(['message_id'], ['colony.chat_messages.id'], name=op.f('fk_chat_reports_message_id_chat_messages')),
    sa.ForeignKeyConstraint(['reported_by_user_id'], ['colony.users.id'], name=op.f('fk_chat_reports_reported_by_user_id_users')),
    sa.ForeignKeyConstraint(['resolved_by_user_id'], ['colony.users.id'], name=op.f('fk_chat_reports_resolved_by_user_id_users')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_chat_reports')),
    sa.UniqueConstraint('message_id', 'reported_by_user_id', name=op.f('uq_chat_reports_message_id_reported_by_user_id')),
    schema='colony'
    )
    op.create_index('ix_chat_reports_open', 'chat_reports', ['message_id'], unique=False, schema='colony', postgresql_where=sa.text('resolved_at IS NULL'))


def downgrade() -> None:
    raise NotImplementedError("Migrations only go forward")
