"""Tie each bot chat message's store to its conversation's store.

Replaces the single-column conversation FK with a composite (conversation_id,
store_id) FK, so a message can never carry another store's id.

Revision ID: f3a4b5c6d7e8
Revises: e2f3a4b5c6d7
"""

from collections.abc import Sequence

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "f3a4b5c6d7e8"
down_revision: str | Sequence[str] | None = "e2f3a4b5c6d7"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_unique_constraint(
        "uq_bot_conversations_id_store", "bot_conversations", ["id", "store_id"]
    )
    op.drop_constraint(
        "bot_chat_messages_conversation_id_fkey", "bot_chat_messages", type_="foreignkey"
    )
    # Fails, and rolls the whole revision back, if an existing message's store
    # differs from its conversation's.
    op.create_foreign_key(
        "fk_bot_chat_messages_conversation_store",
        "bot_chat_messages",
        "bot_conversations",
        ["conversation_id", "store_id"],
        ["id", "store_id"],
        ondelete="CASCADE",
    )


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_constraint(
        "fk_bot_chat_messages_conversation_store", "bot_chat_messages", type_="foreignkey"
    )
    op.create_foreign_key(
        "bot_chat_messages_conversation_id_fkey",
        "bot_chat_messages",
        "bot_conversations",
        ["conversation_id"],
        ["id"],
        ondelete="CASCADE",
    )
    op.drop_constraint("uq_bot_conversations_id_store", "bot_conversations", type_="unique")
