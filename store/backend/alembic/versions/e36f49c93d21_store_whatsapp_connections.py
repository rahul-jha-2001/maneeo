"""Add store WhatsApp connections and signup sessions

Revision ID: e36f49c93d21
Revises: a4b5c6d7e8f9
Create Date: 2026-12-15 18:24:50.353640

"""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "e36f49c93d21"
down_revision: str | Sequence[str] | None = "a4b5c6d7e8f9"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


ROUTED_TABLES = ("bot_conversations", "bot_chat_messages", "orders", "bot_outbox")


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table(
        "whatsapp_credentials",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("key_version", sa.Text(), nullable=False),
        sa.Column("wrapped_data_key", sa.LargeBinary(), nullable=False),
        sa.Column("encrypted_payload", sa.LargeBinary(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_table(
        "store_whatsapp_connections",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("connected_by_user_id", sa.UUID(), nullable=True),
        sa.Column("meta_phone_number_id", sa.Text(), nullable=False),
        sa.Column("meta_waba_id", sa.Text(), nullable=False),
        sa.Column("display_phone_number", sa.Text(), nullable=False),
        sa.Column("verified_name", sa.Text(), nullable=True),
        sa.Column("credential_ref", sa.UUID(), nullable=True),
        sa.Column("status", sa.Text(), nullable=False),
        sa.Column("provisioning_step", sa.Text(), nullable=False),
        sa.Column("provisioning_deadline", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "last_progress_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column("last_error_code", sa.Text(), nullable=True),
        sa.Column("retired_reason", sa.Text(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("activated_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("disconnected_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("first_reply_verified_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.CheckConstraint(
            "provisioning_step IN ('verified','subscribed','synced','ready')",
            name="ck_whatsapp_step",
        ),
        sa.CheckConstraint(
            "status <> 'active' OR (credential_ref IS NOT NULL AND "
            "provisioning_step = 'ready' AND activated_at IS NOT NULL)",
            name="ck_whatsapp_active",
        ),
        sa.CheckConstraint(
            "status IN ('provisioning','active','needs_attention','retired')",
            name="ck_whatsapp_status",
        ),
        sa.ForeignKeyConstraint(["connected_by_user_id"], ["users.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(
            ["credential_ref"],
            ["whatsapp_credentials.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("credential_ref"),
        sa.UniqueConstraint("id", "store_id", name="uq_whatsapp_connection_store"),
    )
    op.create_index(
        "ix_whatsapp_waba", "store_whatsapp_connections", ["meta_waba_id"], unique=False
    )
    op.create_index(
        "uq_whatsapp_current_number",
        "store_whatsapp_connections",
        ["meta_phone_number_id"],
        unique=True,
        postgresql_where=sa.text("status <> 'retired'"),
    )
    op.create_index(
        "uq_whatsapp_current_store",
        "store_whatsapp_connections",
        ["store_id"],
        unique=True,
        postgresql_where=sa.text("status <> 'retired'"),
    )
    op.create_table(
        "whatsapp_signup_sessions",
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("initiated_by_user_id", sa.UUID(), nullable=False),
        sa.Column("connection_id", sa.UUID(), nullable=True),
        sa.Column("handoff_digest", sa.LargeBinary(), nullable=False),
        sa.Column("handoff_used_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("browser_session_digest", sa.LargeBinary(), nullable=True),
        sa.Column("credential_id", sa.UUID(), nullable=True),
        sa.Column("meta_waba_id", sa.Text(), nullable=True),
        sa.Column("candidate_phone_number_ids", postgresql.ARRAY(sa.Text()), nullable=True),
        sa.Column("status", sa.Text(), server_default="open", nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("processing_started_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("last_error_code", sa.Text(), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.CheckConstraint(
            "status IN ('open','choosing_number','processing',"
            "'completed','cancelled','expired','failed')",
            name="ck_whatsapp_signup_status",
        ),
        sa.CheckConstraint("expires_at > created_at", name="ck_whatsapp_signup_expiry"),
        sa.ForeignKeyConstraint(
            ["connection_id", "store_id"],
            ["store_whatsapp_connections.id", "store_whatsapp_connections.store_id"],
            name="fk_whatsapp_signup_connection_store",
        ),
        sa.ForeignKeyConstraint(
            ["credential_id"],
            ["whatsapp_credentials.id"],
        ),
        sa.ForeignKeyConstraint(
            ["initiated_by_user_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("browser_session_digest"),
        sa.UniqueConstraint("credential_id"),
        sa.UniqueConstraint("handoff_digest"),
    )
    op.create_index(
        "ix_whatsapp_signup_store",
        "whatsapp_signup_sessions",
        ["store_id", "created_at"],
        unique=False,
    )

    op.add_column("bot_conversations", sa.Column("bot_paused_until", sa.DateTime(timezone=True)))
    op.add_column("bot_chat_messages", sa.Column("failure_reason", sa.Text()))
    op.add_column(
        "bot_chat_messages", sa.Column("author", sa.Text(), server_default="bot", nullable=False)
    )
    op.create_check_constraint(
        "ck_bot_chat_messages_author", "bot_chat_messages", "author IN ('customer','bot','owner')"
    )
    op.execute("UPDATE bot_chat_messages SET author='customer' WHERE direction='in'")
    op.execute(
        "UPDATE bot_chat_messages SET send_status='failed', failure_reason='legacy_route_removed' "
        "WHERE direction='out' AND send_status='pending'"
    )
    for table in ROUTED_TABLES:
        constraint = f"fk_{table}_whatsapp_store"
        op.add_column(table, sa.Column("whatsapp_connection_id", sa.UUID()))
        op.create_foreign_key(
            constraint,
            table,
            "store_whatsapp_connections",
            ["whatsapp_connection_id", "store_id"],
            ["id", "store_id"],
            postgresql_not_valid=True,
        )
        op.execute(f"ALTER TABLE {table} VALIDATE CONSTRAINT {constraint}")


def downgrade() -> None:
    # Leave legacy failures terminal. A downgrade must not resend old replies.
    for table in reversed(ROUTED_TABLES):
        op.drop_constraint(f"fk_{table}_whatsapp_store", table, type_="foreignkey")
        op.drop_column(table, "whatsapp_connection_id")
    op.drop_constraint("ck_bot_chat_messages_author", "bot_chat_messages", type_="check")
    op.drop_column("bot_chat_messages", "author")
    op.drop_column("bot_chat_messages", "failure_reason")
    op.drop_column("bot_conversations", "bot_paused_until")
    op.drop_table("whatsapp_signup_sessions")
    op.drop_table("store_whatsapp_connections")
    op.drop_table("whatsapp_credentials")
