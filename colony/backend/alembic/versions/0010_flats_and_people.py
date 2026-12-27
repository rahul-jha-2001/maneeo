"""Flats and people: users exist from the day they are added, and are linked to flats and
to societies. Builders go away.

Revision ID: 0010_flats_and_people
Revises: 0009_bill_audience
"""

import sqlalchemy as sa

from alembic import op

revision = "0010_flats_and_people"
down_revision = "0009_bill_audience"
branch_labels = None
depends_on = None

# table, old column, new column, table it now points to
RENAMED = (
    ("guard_shifts", "membership_id", "role_id", "society_roles"),
    ("worker_categories", "membership_id", "role_id", "society_roles"),
    ("service_requests", "assigned_to_membership_id", "assigned_to_role_id", "society_roles"),
    ("service_request_events", "assigned_to_membership_id", "assigned_to_role_id", "society_roles"),
    ("gate_visits", "daily_help_id", "gate_code_id", "gate_codes"),
)


def upgrade() -> None:
    # Written before any society used the app, so there is nothing to carry over.
    if op.get_bind().scalar(sa.text("SELECT EXISTS (SELECT FROM colony.societies)")):
        raise RuntimeError("This database has societies in it. Start from an empty one.")
    op.create_table(
        "gate_codes",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("code", sa.Text(), nullable=False),
        sa.Column("photo_file_id", sa.UUID(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("code ~ '^[0-9]{4}$'", name=op.f("ck_gate_codes_code")),
        sa.ForeignKeyConstraint(
            ["society_id", "photo_file_id"],
            ["colony.files.society_id", "colony.files.id"],
            name="fk_gate_codes_photo_file_id",
        ),
        sa.ForeignKeyConstraint(
            ["society_id"], ["colony.societies.id"], name=op.f("fk_gate_codes_society_id_societies")
        ),
        sa.ForeignKeyConstraint(
            ["user_id"], ["colony.users.id"], name=op.f("fk_gate_codes_user_id_users")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_gate_codes")),
        sa.UniqueConstraint("society_id", "id", name=op.f("uq_gate_codes_society_id_id")),
        sa.UniqueConstraint("society_id", "user_id", name=op.f("uq_gate_codes_society_id_user_id")),
        schema="colony",
    )
    op.create_index(
        op.f("ix_colony_gate_codes_user_id"),
        "gate_codes",
        ["user_id"],
        unique=False,
        schema="colony",
    )
    op.create_index(
        "uq_gate_codes_code",
        "gate_codes",
        ["society_id", "code"],
        unique=True,
        schema="colony",
        postgresql_where=sa.text("is_active"),
    )
    op.create_table(
        "society_roles",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("role", sa.Text(), nullable=False),
        sa.Column("block_id", sa.UUID(), nullable=True),
        sa.Column("pin_hash", sa.Text(), nullable=True),
        sa.Column("pin_failures", sa.Integer(), nullable=False),
        sa.Column("pin_locked_until", sa.DateTime(timezone=True), nullable=True),
        sa.Column("status", sa.Text(), nullable=False),
        sa.Column("starts_on", sa.Date(), nullable=False),
        sa.Column("ends_on", sa.Date(), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "(role = 'secretary') = (block_id IS NOT NULL)",
            name=op.f("ck_society_roles_secretary_block"),
        ),
        sa.CheckConstraint(
            "(status = 'ended') = (ends_on IS NOT NULL)",
            name=op.f("ck_society_roles_ended_has_date"),
        ),
        sa.CheckConstraint(
            "role = 'guard' OR pin_hash IS NULL", name=op.f("ck_society_roles_pin_is_for_guards")
        ),
        sa.CheckConstraint(
            "role IN ('admin', 'manager', 'accountant', 'secretary', 'worker', 'guard')",
            name=op.f("ck_society_roles_role"),
        ),
        sa.CheckConstraint("status IN ('active', 'ended')", name=op.f("ck_society_roles_status")),
        sa.ForeignKeyConstraint(
            ["society_id", "block_id"],
            ["colony.blocks.society_id", "colony.blocks.id"],
            name="fk_society_roles_block_id",
        ),
        sa.ForeignKeyConstraint(
            ["society_id"],
            ["colony.societies.id"],
            name=op.f("fk_society_roles_society_id_societies"),
        ),
        sa.ForeignKeyConstraint(
            ["user_id"], ["colony.users.id"], name=op.f("fk_society_roles_user_id_users")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_society_roles")),
        sa.UniqueConstraint("society_id", "id", name=op.f("uq_society_roles_society_id_id")),
        schema="colony",
    )
    op.create_index(
        op.f("ix_colony_society_roles_user_id"),
        "society_roles",
        ["user_id"],
        unique=False,
        schema="colony",
    )
    op.create_index(
        "uq_society_roles_live",
        "society_roles",
        ["society_id", "user_id", "role", "block_id"],
        unique=True,
        schema="colony",
        postgresql_nulls_not_distinct=True,
        postgresql_where=sa.text("status = 'active'"),
    )
    op.create_table(
        "flat_users",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("flat_id", sa.UUID(), nullable=False),
        sa.Column("user_id", sa.UUID(), nullable=False),
        sa.Column("relation", sa.Text(), nullable=False),
        sa.Column("household_of_id", sa.UUID(), nullable=True),
        sa.Column("lives_here", sa.Boolean(), nullable=False),
        sa.Column("approves_visitors", sa.Boolean(), nullable=False),
        sa.Column("sees_bills", sa.Boolean(), nullable=False),
        sa.Column("pays_bills", sa.Boolean(), nullable=False),
        sa.Column("added_by_user_id", sa.UUID(), nullable=True),
        sa.Column("status", sa.Text(), nullable=False),
        sa.Column("starts_on", sa.Date(), nullable=False),
        sa.Column("ends_on", sa.Date(), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "(status = 'ended') = (ends_on IS NOT NULL)", name=op.f("ck_flat_users_ended_has_date")
        ),
        sa.CheckConstraint(
            "relation = 'family' OR household_of_id IS NULL", name=op.f("ck_flat_users_household")
        ),
        sa.CheckConstraint(
            "relation IN ('owner', 'tenant', 'family') OR NOT (lives_here OR approves_visitors OR sees_bills)",
            name=op.f("ck_flat_users_help_has_no_rights"),
        ),
        sa.CheckConstraint(
            "relation IN ('owner', 'tenant', 'family', 'maid', 'cook', 'driver', 'nanny', 'gardener', 'helper')",
            name=op.f("ck_flat_users_relation"),
        ),
        sa.CheckConstraint("status IN ('active', 'ended')", name=op.f("ck_flat_users_status")),
        sa.CheckConstraint(
            "NOT approves_visitors OR lives_here", name=op.f("ck_flat_users_approver_lives_here")
        ),
        sa.CheckConstraint(
            "NOT pays_bills OR sees_bills", name=op.f("ck_flat_users_payer_sees_bills")
        ),
        sa.CheckConstraint(
            "ends_on IS NULL OR ends_on >= starts_on", name=op.f("ck_flat_users_dates")
        ),
        sa.ForeignKeyConstraint(
            ["added_by_user_id"],
            ["colony.users.id"],
            name=op.f("fk_flat_users_added_by_user_id_users"),
        ),
        sa.ForeignKeyConstraint(
            ["society_id", "flat_id"],
            ["colony.flats.society_id", "colony.flats.id"],
            name="fk_flat_users_flat_id",
        ),
        sa.ForeignKeyConstraint(
            ["society_id", "household_of_id"],
            ["colony.flat_users.society_id", "colony.flat_users.id"],
            name="fk_flat_users_household_of_id",
        ),
        sa.ForeignKeyConstraint(
            ["society_id"], ["colony.societies.id"], name=op.f("fk_flat_users_society_id_societies")
        ),
        sa.ForeignKeyConstraint(
            ["user_id"], ["colony.users.id"], name=op.f("fk_flat_users_user_id_users")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_flat_users")),
        sa.UniqueConstraint("society_id", "id", name=op.f("uq_flat_users_society_id_id")),
        schema="colony",
    )
    op.create_index(
        op.f("ix_colony_flat_users_household_of_id"),
        "flat_users",
        ["household_of_id"],
        unique=False,
        schema="colony",
    )
    op.create_index(
        op.f("ix_colony_flat_users_user_id"),
        "flat_users",
        ["user_id"],
        unique=False,
        schema="colony",
    )
    op.create_index(
        "ix_flat_users_flat", "flat_users", ["society_id", "flat_id"], unique=False, schema="colony"
    )
    op.create_index(
        "uq_flat_users_live",
        "flat_users",
        ["flat_id", "user_id"],
        unique=True,
        schema="colony",
        postgresql_where=sa.text("status = 'active'"),
    )
    for table, old, new, target in RENAMED:
        op.drop_constraint(f"fk_{table}_{old}", table, schema="colony", type_="foreignkey")
        op.alter_column(table, old, new_column_name=new, schema="colony")
        op.create_foreign_key(
            f"fk_{table}_{new}",
            table,
            target,
            ["society_id", new],
            ["society_id", "id"],
            source_schema="colony",
            referent_schema="colony",
        )
    op.drop_constraint(op.f("ck_societies_managed"), "societies", schema="colony", type_="check")
    op.drop_column("societies", "organization_id", schema="colony")
    op.drop_column("societies", "handed_over_at", schema="colony")
    op.drop_constraint(op.f("ck_audit_events_scope"), "audit_events", schema="colony", type_="check")
    op.drop_column("audit_events", "organization_id", schema="colony")
    op.alter_column("audit_events", "society_id", nullable=False, schema="colony")
    for table in (
        "daily_help_flats",
        "daily_help",
        "occupancies",
        "memberships",
        "organization_members",
        "organizations",
    ):
        op.drop_table(table, schema="colony")
    op.alter_column("flats", "block_id", nullable=True, schema="colony")
    op.drop_constraint("uq_flats_block_id_number", "flats", schema="colony", type_="unique")
    op.create_unique_constraint(
        "uq_flats_society_id_block_id_number",
        "flats",
        ["society_id", "block_id", "number"],
        schema="colony",
        postgresql_nulls_not_distinct=True,
    )


def downgrade() -> None:
    raise NotImplementedError("Restore a backup to go back to the old tables")
