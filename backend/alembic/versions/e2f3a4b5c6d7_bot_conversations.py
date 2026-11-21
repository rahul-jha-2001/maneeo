"""Add bot conversation and chat message tables.

Revision ID: e2f3a4b5c6d7
Revises: d1e2f3a4b5c6
"""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "e2f3a4b5c6d7"
down_revision: str | Sequence[str] | None = "d1e2f3a4b5c6"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table(
        "bot_conversations",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("customer_phone", sa.String(length=16), nullable=False),
        sa.Column("thread_seq", sa.Integer(), nullable=False),
        sa.Column("last_message_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("seed_cart", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.PrimaryKeyConstraint("id"),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.UniqueConstraint("store_id", "customer_phone", name="uq_bot_conversations_store_phone"),
    )
    op.create_index(
        op.f("ix_bot_conversations_store_id"), "bot_conversations", ["store_id"], unique=False
    )
    op.create_table(
        "bot_chat_messages",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("conversation_id", sa.UUID(), nullable=False),
        sa.Column("direction", sa.String(length=8), nullable=False),
        sa.Column("kind", sa.String(length=20), nullable=False),
        sa.Column("body", sa.Text(), nullable=False),
        sa.Column("payload", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("whatsapp_message_id", sa.String(length=100), nullable=True),
        sa.Column("outbox_event_id", sa.BigInteger(), nullable=True),
        sa.Column("send_status", sa.String(length=8), nullable=True),
        sa.Column("parse", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint("direction IN ('in', 'out')", name="ck_bot_chat_messages_direction"),
        sa.CheckConstraint(
            "send_status IS NULL OR send_status IN ('pending', 'sent', 'failed')",
            name="ck_bot_chat_messages_send_status",
        ),
        sa.ForeignKeyConstraint(["conversation_id"], ["bot_conversations.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_bot_chat_messages_conversation_created",
        "bot_chat_messages",
        ["conversation_id", "created_at"],
        unique=False,
    )
    op.create_index(
        "ix_bot_chat_messages_pending",
        "bot_chat_messages",
        ["store_id"],
        unique=False,
        postgresql_where=sa.text("send_status = 'pending'"),
    )
    op.create_index(
        "uq_bot_chat_messages_outbox_event",
        "bot_chat_messages",
        ["store_id", "outbox_event_id"],
        unique=True,
        postgresql_where=sa.text("outbox_event_id IS NOT NULL"),
    )
    op.create_index(
        "uq_bot_chat_messages_whatsapp_id",
        "bot_chat_messages",
        ["store_id", "whatsapp_message_id"],
        unique=True,
        postgresql_where=sa.text("whatsapp_message_id IS NOT NULL"),
    )


def downgrade() -> None:
    op.drop_table("bot_chat_messages")
    op.drop_table("bot_conversations")
