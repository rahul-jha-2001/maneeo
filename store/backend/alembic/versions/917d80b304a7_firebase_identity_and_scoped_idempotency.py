"""firebase_identity_and_scoped_idempotency

Revision ID: 917d80b304a7
Revises: a8a719c4c423
Create Date: 2026-10-07 23:43:21.940038

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "917d80b304a7"
down_revision: str | Sequence[str] | None = "a8a719c4c423"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema safely by requiring an empty pre-production database."""
    # 1. Enforce that pre-production database is clean before migrating
    op.execute(
        """
        DO $$
        BEGIN
          IF EXISTS (SELECT 1 FROM users LIMIT 1)
             OR EXISTS (SELECT 1 FROM stores LIMIT 1)
             OR EXISTS (SELECT 1 FROM products LIMIT 1)
             OR EXISTS (SELECT 1 FROM bills LIMIT 1)
             OR EXISTS (SELECT 1 FROM inventory_ledger_entries LIMIT 1) THEN
            RAISE EXCEPTION
              'Firebase identity migration requires an empty pre-production database; '
              'run the documented explicit reset command';
          END IF;
        END $$;
        """
    )

    # 2. Drop legacy device sessions table and indices
    op.drop_index(op.f("ix_device_sessions_refresh_token_hash"), table_name="device_sessions")
    op.drop_index(op.f("ix_device_sessions_user_id"), table_name="device_sessions")
    op.drop_table("device_sessions")

    # 3. Update idempotency records table
    op.add_column(
        "idempotency_records", sa.Column("scope_type", sa.String(length=32), nullable=False)
    )
    op.add_column(
        "idempotency_records", sa.Column("scope_id", sa.String(length=255), nullable=False)
    )
    op.add_column("idempotency_records", sa.Column("user_id", sa.UUID(), nullable=True))
    op.add_column(
        "idempotency_records", sa.Column("http_method", sa.String(length=16), nullable=False)
    )
    op.add_column(
        "idempotency_records", sa.Column("route_template", sa.String(length=255), nullable=False)
    )
    op.add_column(
        "idempotency_records",
        sa.Column("status", sa.String(length=16), nullable=False, server_default="in_progress"),
    )
    op.alter_column(
        "idempotency_records", "response_code", existing_type=sa.Integer(), nullable=True
    )
    op.alter_column("idempotency_records", "response_body", existing_type=sa.Text(), nullable=True)

    op.drop_constraint("uq_idempotency_store_key", "idempotency_records", type_="unique")
    op.create_index(
        op.f("ix_idempotency_records_scope_id"), "idempotency_records", ["scope_id"], unique=False
    )
    op.create_index(
        op.f("ix_idempotency_records_scope_type"),
        "idempotency_records",
        ["scope_type"],
        unique=False,
    )
    op.create_index(
        op.f("ix_idempotency_records_user_id"), "idempotency_records", ["user_id"], unique=False
    )
    op.create_unique_constraint(
        "uq_idempotency_scoped_key",
        "idempotency_records",
        ["scope_type", "scope_id", "http_method", "route_template", "idempotency_key"],
    )
    op.create_check_constraint(
        "ck_idempotency_status",
        "idempotency_records",
        "status IN ('in_progress', 'completed')",
    )
    op.create_foreign_key(
        "fk_idempotency_records_store_id",
        "idempotency_records",
        "stores",
        ["store_id"],
        ["id"],
        ondelete="CASCADE",
    )
    op.create_foreign_key(
        "fk_idempotency_records_user_id",
        "idempotency_records",
        "users",
        ["user_id"],
        ["id"],
        ondelete="CASCADE",
    )

    # 4. Update users table
    op.add_column("users", sa.Column("firebase_uid", sa.Text(), nullable=False))
    op.alter_column(
        "users",
        "phone_number",
        existing_type=sa.VARCHAR(length=20),
        type_=sa.Text(),
        existing_nullable=False,
    )
    op.create_index("ix_users_firebase_uid", "users", ["firebase_uid"], unique=True)
    op.create_unique_constraint("uq_users_firebase_uid", "users", ["firebase_uid"])
    op.create_unique_constraint("uq_users_phone_number", "users", ["phone_number"])
    op.drop_column("users", "password_hash")


def downgrade() -> None:
    """Downgrade schema."""
    raise RuntimeError(
        "Revision 917d80b304a7 is intentionally irreversible after Firebase identity creation; "
        "reset the pre-production database and migrate to the required revision instead"
    )
