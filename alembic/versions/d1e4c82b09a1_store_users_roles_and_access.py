"""store_users_roles_and_access

Revision ID: d1e4c82b09a1
Revises: 917d80b304a7
Create Date: 2026-10-09 12:00:00.000000

"""

import uuid
from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op
from src.stores.join_code import generate_join_code

# revision identifiers, used by Alembic.
revision: str = "d1e4c82b09a1"
down_revision: str | Sequence[str] | None = "917d80b304a7"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

INVENTORY_ROLE_ID = uuid.UUID("10000000-0000-0000-0000-000000000001")
CASHIER_ROLE_ID = uuid.UUID("10000000-0000-0000-0000-000000000002")

PERMISSIONS: list[tuple[str, str]] = [
    ("store.read", "View store details and summary"),
    ("store.users.manage", "Manage store staff, join code, and access requests"),
    ("catalog.read", "View products and search catalog"),
    ("catalog.write", "Create and update products"),
    ("inventory.read", "View inventory levels and stock ledger"),
    ("inventory.adjust", "Adjust product stock levels"),
    ("billing.read", "View bills and bill details"),
    ("billing.create", "Create new draft bills"),
    ("billing.update", "Add, update, and remove bill lines"),
    ("billing.complete", "Complete and checkout bills"),
    ("billing.cancel", "Cancel draft bills"),
    ("imports.execute", "Execute catalog and inventory data imports"),
]

INVENTORY_PERMISSIONS = [
    "store.read",
    "catalog.read",
    "catalog.write",
    "inventory.read",
    "inventory.adjust",
]

CASHIER_PERMISSIONS = [
    "store.read",
    "catalog.read",
    "billing.read",
    "billing.create",
    "billing.update",
    "billing.complete",
    "billing.cancel",
]


def upgrade() -> None:
    # 1. Refuse migration if an existing store has zero or more than one owner membership
    op.execute(
        """
        DO $$
        BEGIN
            IF EXISTS (
                SELECT s.id
                FROM stores s
                LEFT JOIN store_memberships sm ON s.id = sm.store_id AND sm.role = 'owner'
                GROUP BY s.id
                HAVING COUNT(sm.id) <> 1
            ) THEN
                RAISE EXCEPTION 'Every existing store must have exactly one owner membership';
            END IF;
        END $$;
        """
    )

    # 2. Add and backfill users.display_name
    op.add_column("users", sa.Column("display_name", sa.Text(), nullable=True))
    op.execute(
        """
        UPDATE users
        SET display_name = 'User ' || SUBSTRING(phone_number FROM 8)
        WHERE display_name IS NULL OR display_name = ''
        """
    )
    op.alter_column("users", "display_name", nullable=False)

    # 3. Add unique store join codes for existing stores
    op.add_column("stores", sa.Column("join_code", sa.String(length=6), nullable=True))
    connection = op.get_bind()
    stores = connection.execute(sa.text("SELECT id FROM stores")).fetchall()
    used_codes: set[str] = set()
    for store_row in stores:
        while True:
            code = generate_join_code()
            if code not in used_codes:
                used_codes.add(code)
                connection.execute(
                    sa.text("UPDATE stores SET join_code = :code WHERE id = :id"),
                    {"code": code, "id": store_row[0]},
                )
                break
    op.alter_column("stores", "join_code", nullable=False)
    op.create_index(op.f("ix_stores_join_code"), "stores", ["join_code"], unique=True)

    # 4. Update store_memberships: add columns, migrate data, add constraints, drop old role column
    op.add_column(
        "store_memberships",
        sa.Column("membership_type", sa.String(length=20), nullable=True),
    )
    op.add_column(
        "store_memberships",
        sa.Column("status", sa.String(length=20), server_default="active", nullable=False),
    )
    op.add_column(
        "store_memberships",
        sa.Column("version", sa.Integer(), server_default="1", nullable=False),
    )
    op.add_column(
        "store_memberships",
        sa.Column("approved_by_user_id", sa.UUID(), nullable=True),
    )
    op.add_column(
        "store_memberships",
        sa.Column("approved_at", sa.DateTime(timezone=True), nullable=True),
    )

    op.execute(
        """
        UPDATE store_memberships
        SET membership_type = CASE WHEN role = 'owner' THEN 'owner' ELSE 'staff' END,
            status = 'active'
        """
    )
    op.alter_column("store_memberships", "membership_type", nullable=False)

    op.create_foreign_key(
        "fk_store_memberships_approved_by_user_id",
        "store_memberships",
        "users",
        ["approved_by_user_id"],
        ["id"],
        ondelete="SET NULL",
    )
    op.create_index(
        "uq_store_single_owner",
        "store_memberships",
        ["store_id"],
        unique=True,
        postgresql_where=sa.text("membership_type = 'owner'"),
    )
    op.create_check_constraint(
        "chk_store_memberships_type",
        "store_memberships",
        "membership_type IN ('owner', 'staff')",
    )
    op.create_check_constraint(
        "chk_store_memberships_status",
        "store_memberships",
        "status IN ('active', 'suspended')",
    )
    op.create_check_constraint(
        "chk_store_memberships_owner_active",
        "store_memberships",
        "membership_type != 'owner' OR status = 'active'",
    )
    op.drop_column("store_memberships", "role")

    # 5. Create roles, permissions, role_permissions, membership_roles
    op.create_table(
        "roles",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("code", sa.String(length=50), nullable=False),
        sa.Column("name", sa.String(length=100), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(op.f("ix_roles_code"), "roles", ["code"], unique=True)

    op.create_table(
        "permissions",
        sa.Column("code", sa.String(length=100), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.PrimaryKeyConstraint("code"),
    )

    op.create_table(
        "role_permissions",
        sa.Column("role_id", sa.UUID(), nullable=False),
        sa.Column("permission_code", sa.String(length=100), nullable=False),
        sa.ForeignKeyConstraint(["permission_code"], ["permissions.code"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["role_id"], ["roles.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("role_id", "permission_code"),
    )

    op.create_table(
        "membership_roles",
        sa.Column("membership_id", sa.UUID(), nullable=False),
        sa.Column("role_id", sa.UUID(), nullable=False),
        sa.Column("assigned_by_user_id", sa.UUID(), nullable=False),
        sa.Column("assigned_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["assigned_by_user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["membership_id"], ["store_memberships.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["role_id"], ["roles.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("membership_id", "role_id"),
    )

    # 6. Create store_access_requests
    op.create_table(
        "store_access_requests",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("status", sa.String(length=20), server_default="pending", nullable=False),
        sa.Column("version", sa.Integer(), server_default="1", nullable=False),
        sa.Column("requested_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("decided_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("decided_by_user_id", sa.UUID(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('pending', 'approved', 'rejected')",
            name="chk_store_access_requests_status",
        ),
        sa.ForeignKeyConstraint(["decided_by_user_id"], ["users.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_store_access_requests_store_id"),
        "store_access_requests",
        ["store_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_store_access_requests_user_id"),
        "store_access_requests",
        ["user_id"],
        unique=False,
    )
    op.create_index(
        "uq_store_access_requests_pending",
        "store_access_requests",
        ["store_id", "user_id"],
        unique=True,
        postgresql_where=sa.text("status = 'pending'"),
    )

    # 7. Create store_access_audit_events
    op.create_table(
        "store_access_audit_events",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("actor_user_id", sa.UUID(), nullable=False),
        sa.Column("target_user_id", sa.UUID(), nullable=False),
        sa.Column("membership_id", sa.UUID(), nullable=True),
        sa.Column("access_request_id", sa.UUID(), nullable=True),
        sa.Column("action", sa.String(length=50), nullable=False),
        sa.Column("before_state", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("after_state", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("request_id", sa.String(length=128), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "action IN ('access_requested', 'access_approved', 'access_rejected', "
            "'roles_replaced', 'membership_suspended', 'membership_reactivated')",
            name="chk_store_access_audit_events_action",
        ),
        sa.ForeignKeyConstraint(
            ["access_request_id"],
            ["store_access_requests.id"],
            ondelete="SET NULL",
        ),
        sa.ForeignKeyConstraint(["actor_user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["membership_id"], ["store_memberships.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["target_user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_store_access_audit_events_actor_user_id"),
        "store_access_audit_events",
        ["actor_user_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_store_access_audit_events_store_id"),
        "store_access_audit_events",
        ["store_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_store_access_audit_events_target_user_id"),
        "store_access_audit_events",
        ["target_user_id"],
        unique=False,
    )

    # 8. Seed permissions, roles, and role_permissions
    for code, desc in PERMISSIONS:
        connection.execute(
            sa.text("INSERT INTO permissions (code, description) VALUES (:code, :desc)"),
            {"code": code, "desc": desc},
        )

    connection.execute(
        sa.text(
            "INSERT INTO roles (id, code, name, description) "
            "VALUES (:id, 'inventory', 'Inventory Manager', "
            "'Manages catalog products and inventory stock')"
        ),
        {"id": INVENTORY_ROLE_ID},
    )
    connection.execute(
        sa.text(
            "INSERT INTO roles (id, code, name, description) "
            "VALUES (:id, 'cashier', 'Cashier', 'Manages billing and sales transactions')"
        ),
        {"id": CASHIER_ROLE_ID},
    )

    for p in INVENTORY_PERMISSIONS:
        connection.execute(
            sa.text(
                "INSERT INTO role_permissions (role_id, permission_code) "
                "VALUES (:role_id, :permission_code)"
            ),
            {"role_id": INVENTORY_ROLE_ID, "permission_code": p},
        )

    for p in CASHIER_PERMISSIONS:
        connection.execute(
            sa.text(
                "INSERT INTO role_permissions (role_id, permission_code) "
                "VALUES (:role_id, :permission_code)"
            ),
            {"role_id": CASHIER_ROLE_ID, "permission_code": p},
        )


def downgrade() -> None:
    raise NotImplementedError("This migration is intentionally irreversible.")
