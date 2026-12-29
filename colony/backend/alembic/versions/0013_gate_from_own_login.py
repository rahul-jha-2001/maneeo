"""Gate entry uses a person's own login instead of a shared gate phone and PIN.

Revision ID: 0013_gate_from_own_login
Revises: 0012_gate_online_only
"""

import sqlalchemy as sa

from alembic import op

revision = "0013_gate_from_own_login"
down_revision = "0012_gate_online_only"
branch_labels = None
depends_on = None

OLD_EVENT_KINDS = (
    "kind IN ('arrived', 'approved', 'refused', 'no_response', "
    "'entered', 'left', 'corrected', 'confirmed', 'disputed', 'purged')"
)
NEW_EVENT_KINDS = (
    "kind IN ('arrived', 'approved', 'refused', 'no_response', 'asked_again', "
    "'turned_away', 'entered', 'left', 'corrected', 'confirmed', 'disputed', 'purged')"
)
OLD_VISIT_STATUSES = "status IN ('waiting', 'approved', 'refused', 'inside', 'left')"
NEW_VISIT_STATUSES = "status IN ('waiting', 'approved', 'refused', 'turned_away', 'inside', 'left')"


def upgrade() -> None:
    # 1. guard_shifts: end open shifts, backfill user_id & gate_id, swap constraints and columns.
    op.execute(
        "UPDATE colony.guard_shifts SET ended_at = GREATEST(started_at, now()) "
        "WHERE ended_at IS NULL"
    )
    op.add_column("guard_shifts", sa.Column("user_id", sa.UUID(), nullable=True), schema="colony")
    op.add_column("guard_shifts", sa.Column("gate_id", sa.UUID(), nullable=True), schema="colony")
    op.execute(
        "UPDATE colony.guard_shifts s SET user_id = r.user_id "
        "FROM colony.society_roles r WHERE r.id = s.role_id"
    )
    op.execute(
        "UPDATE colony.guard_shifts s SET gate_id = d.gate_id "
        "FROM colony.gate_devices d WHERE d.id = s.gate_device_id"
    )
    op.alter_column("guard_shifts", "user_id", nullable=False, schema="colony")
    op.alter_column("guard_shifts", "gate_id", nullable=False, schema="colony")
    op.create_foreign_key(
        op.f("fk_guard_shifts_user_id_users"),
        "guard_shifts",
        "users",
        ["user_id"],
        ["id"],
        source_schema="colony",
        referent_schema="colony",
    )
    op.create_foreign_key(
        "fk_guard_shifts_gate_id",
        "guard_shifts",
        "gates",
        ["society_id", "gate_id"],
        ["society_id", "id"],
        source_schema="colony",
        referent_schema="colony",
    )
    op.drop_index("uq_guard_shifts_open", table_name="guard_shifts", schema="colony")
    op.drop_constraint(
        "fk_guard_shifts_gate_device_id", "guard_shifts", schema="colony", type_="foreignkey"
    )
    op.drop_constraint(
        "fk_guard_shifts_role_id", "guard_shifts", schema="colony", type_="foreignkey"
    )
    op.drop_column("guard_shifts", "gate_device_id", schema="colony")
    op.drop_column("guard_shifts", "role_id", schema="colony")
    op.create_index(
        "uq_guard_shifts_open",
        "guard_shifts",
        ["society_id", "user_id"],
        unique=True,
        schema="colony",
        postgresql_where=sa.text("ended_at IS NULL"),
    )

    # 2. gate_events: drop gate_device_id and shift check, allow asked_again and turned_away.
    op.drop_constraint(op.f("ck_gate_events_shift"), "gate_events", schema="colony", type_="check")
    op.drop_constraint(
        "fk_gate_events_gate_device_id", "gate_events", schema="colony", type_="foreignkey"
    )
    op.drop_column("gate_events", "gate_device_id", schema="colony")
    op.drop_constraint(op.f("ck_gate_events_kind"), "gate_events", schema="colony", type_="check")
    op.create_check_constraint(
        op.f("ck_gate_events_kind"), "gate_events", NEW_EVENT_KINDS, schema="colony"
    )

    # 3. gate_visits: add asked_at backfilled from arrived_at, turned_away status, unique photo.
    op.add_column(
        "gate_visits",
        sa.Column("asked_at", sa.DateTime(timezone=True), nullable=True),
        schema="colony",
    )
    op.execute("UPDATE colony.gate_visits SET asked_at = arrived_at")
    op.alter_column("gate_visits", "asked_at", nullable=False, schema="colony")
    op.drop_constraint(op.f("ck_gate_visits_status"), "gate_visits", schema="colony", type_="check")
    op.create_check_constraint(
        op.f("ck_gate_visits_status"), "gate_visits", NEW_VISIT_STATUSES, schema="colony"
    )
    op.create_index(
        "uq_gate_visits_photo",
        "gate_visits",
        ["photo_file_id"],
        unique=True,
        schema="colony",
        postgresql_where=sa.text("photo_file_id IS NOT NULL"),
    )

    # 4. society_roles & gate_devices: drop PIN columns/check and gate_devices table.
    op.drop_constraint(
        op.f("ck_society_roles_pin_is_for_guards"), "society_roles", schema="colony", type_="check"
    )
    op.drop_column("society_roles", "pin_hash", schema="colony")
    op.drop_column("society_roles", "pin_failures", schema="colony")
    op.drop_column("society_roles", "pin_locked_until", schema="colony")
    op.drop_table("gate_devices", schema="colony")


def downgrade() -> None:
    """Restore the gate-phone schema.

    What cannot come back:
    - Enrolment codes, device tokens, device labels and PINs are gone; restored gate_devices are
      synthetic revoked rows (one per gate with shifts) and PINs are NULL.
    - Open shifts beyond the newest one at each gate are ended because the old schema allows only
      one open shift per gate device.
    - Shifts recorded by someone without a guard role map to any society_role they hold in that
      society (or a newly created ended guard role if none exists).
    - Visits with status 'turned_away' map to 'refused'; events with kind 'turned_away' map to
      'refused' and 'asked_again' map to 'no_response'.
    - asked_at timestamps are dropped.
    """
    # 1. Restore PIN columns on society_roles.
    op.add_column("society_roles", sa.Column("pin_hash", sa.Text(), nullable=True), schema="colony")
    op.add_column(
        "society_roles",
        sa.Column("pin_failures", sa.Integer(), nullable=False, server_default=sa.text("0")),
        schema="colony",
    )
    op.alter_column("society_roles", "pin_failures", server_default=None, schema="colony")
    op.add_column(
        "society_roles",
        sa.Column("pin_locked_until", sa.DateTime(timezone=True), nullable=True),
        schema="colony",
    )
    op.create_check_constraint(
        op.f("ck_society_roles_pin_is_for_guards"),
        "society_roles",
        "role = 'guard' OR pin_hash IS NULL",
        schema="colony",
    )

    # 2. Recreate gate_devices and seed one revoked row per (society_id, gate_id) in guard_shifts.
    op.create_table(
        "gate_devices",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("gate_id", sa.UUID(), nullable=False),
        sa.Column("label", sa.Text(), nullable=False),
        sa.Column("enrol_code_hash", sa.Text(), nullable=True),
        sa.Column("enrol_expires_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("token_hash", sa.Text(), nullable=True),
        sa.Column("enrolled_by_user_id", sa.UUID(), nullable=False),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["enrolled_by_user_id"],
            ["colony.users.id"],
            name=op.f("fk_gate_devices_enrolled_by_user_id_users"),
        ),
        sa.ForeignKeyConstraint(
            ["society_id", "gate_id"],
            ["colony.gates.society_id", "colony.gates.id"],
            name="fk_gate_devices_gate_id",
        ),
        sa.ForeignKeyConstraint(
            ["society_id"], ["colony.societies.id"], name=op.f("fk_gate_devices_society_id_societies")
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_gate_devices")),
        sa.UniqueConstraint("enrol_code_hash", name=op.f("uq_gate_devices_enrol_code_hash")),
        sa.UniqueConstraint("society_id", "id", name=op.f("uq_gate_devices_society_id_id")),
        sa.UniqueConstraint("token_hash", name=op.f("uq_gate_devices_token_hash")),
        schema="colony",
    )
    op.execute(
        "INSERT INTO colony.gate_devices "
        "(id, society_id, gate_id, label, enrolled_by_user_id, revoked_at, created_at) "
        "SELECT DISTINCT ON (s.society_id, s.gate_id) "
        "gen_random_uuid(), s.society_id, s.gate_id, 'Restored gate', s.user_id, now(), now() "
        "FROM colony.guard_shifts s "
        "ORDER BY s.society_id, s.gate_id, s.started_at"
    )

    # 3. Restore guard_shifts.gate_device_id and role_id.
    op.drop_index("uq_guard_shifts_open", table_name="guard_shifts", schema="colony")
    op.add_column(
        "guard_shifts", sa.Column("gate_device_id", sa.UUID(), nullable=True), schema="colony"
    )
    op.add_column("guard_shifts", sa.Column("role_id", sa.UUID(), nullable=True), schema="colony")
    op.execute(
        "WITH ranked AS ("
        "  SELECT id, row_number() OVER "
        "    (PARTITION BY society_id, gate_id ORDER BY started_at DESC, id) AS rn "
        "  FROM colony.guard_shifts WHERE ended_at IS NULL"
        ") "
        "UPDATE colony.guard_shifts s SET ended_at = GREATEST(s.started_at, now()) "
        "FROM ranked r WHERE s.id = r.id AND r.rn > 1"
    )
    op.execute(
        "UPDATE colony.guard_shifts s SET gate_device_id = d.id "
        "FROM colony.gate_devices d WHERE d.society_id = s.society_id AND d.gate_id = s.gate_id"
    )
    # Ensure every shift's user has at least an ended guard role if all their roles are missing.
    op.execute(
        "INSERT INTO colony.society_roles "
        "(id, society_id, user_id, role, status, starts_on, ends_on, created_at, updated_at) "
        "SELECT DISTINCT gen_random_uuid(), s.society_id, s.user_id, 'guard', 'ended', "
        "CURRENT_DATE, CURRENT_DATE, now(), now() "
        "FROM colony.guard_shifts s "
        "WHERE NOT EXISTS ("
        "  SELECT 1 FROM colony.society_roles r "
        "  WHERE r.society_id = s.society_id AND r.user_id = s.user_id"
        ")"
    )
    op.execute(
        "UPDATE colony.guard_shifts s SET role_id = ("
        "  SELECT r.id FROM colony.society_roles r "
        "  WHERE r.society_id = s.society_id AND r.user_id = s.user_id "
        "  ORDER BY (r.role = 'guard') DESC, (r.status = 'active') DESC, r.created_at DESC "
        "  LIMIT 1"
        ")"
    )
    op.alter_column("guard_shifts", "gate_device_id", nullable=False, schema="colony")
    op.alter_column("guard_shifts", "role_id", nullable=False, schema="colony")
    op.create_foreign_key(
        "fk_guard_shifts_gate_device_id",
        "guard_shifts",
        "gate_devices",
        ["society_id", "gate_device_id"],
        ["society_id", "id"],
        source_schema="colony",
        referent_schema="colony",
    )
    op.create_foreign_key(
        "fk_guard_shifts_role_id",
        "guard_shifts",
        "society_roles",
        ["society_id", "role_id"],
        ["society_id", "id"],
        source_schema="colony",
        referent_schema="colony",
    )
    op.create_index(
        "uq_guard_shifts_open",
        "guard_shifts",
        ["gate_device_id"],
        unique=True,
        schema="colony",
        postgresql_where=sa.text("ended_at IS NULL"),
    )

    # 4. Restore gate_events.gate_device_id and old event kinds before dropping user_id/gate_id.
    op.add_column(
        "gate_events", sa.Column("gate_device_id", sa.UUID(), nullable=True), schema="colony"
    )
    op.execute("ALTER TABLE colony.gate_events DISABLE TRIGGER gate_events_permanent")
    op.execute("UPDATE colony.gate_events SET kind = 'refused' WHERE kind = 'turned_away'")
    op.execute("UPDATE colony.gate_events SET kind = 'no_response' WHERE kind = 'asked_again'")
    op.execute(
        "UPDATE colony.gate_events e SET gate_device_id = s.gate_device_id "
        "FROM colony.guard_shifts s WHERE s.id = e.guard_shift_id"
    )
    op.execute("ALTER TABLE colony.gate_events ENABLE TRIGGER gate_events_permanent")
    op.drop_constraint(op.f("ck_gate_events_kind"), "gate_events", schema="colony", type_="check")
    op.create_check_constraint(
        op.f("ck_gate_events_kind"), "gate_events", OLD_EVENT_KINDS, schema="colony"
    )
    op.create_foreign_key(
        "fk_gate_events_gate_device_id",
        "gate_events",
        "gate_devices",
        ["society_id", "gate_device_id"],
        ["society_id", "id"],
        source_schema="colony",
        referent_schema="colony",
    )
    op.create_check_constraint(
        op.f("ck_gate_events_shift"),
        "gate_events",
        "gate_device_id IS NULL OR guard_shift_id IS NOT NULL",
        schema="colony",
    )

    # Drop guard_shifts.gate_id and user_id now that gate_events no longer needs them.
    op.drop_constraint(
        "fk_guard_shifts_gate_id", "guard_shifts", schema="colony", type_="foreignkey"
    )
    op.drop_constraint(
        op.f("fk_guard_shifts_user_id_users"), "guard_shifts", schema="colony", type_="foreignkey"
    )
    op.drop_column("guard_shifts", "gate_id", schema="colony")
    op.drop_column("guard_shifts", "user_id", schema="colony")

    # 5. Restore gate_visits.
    op.drop_index("uq_gate_visits_photo", table_name="gate_visits", schema="colony")
    op.execute("UPDATE colony.gate_visits SET status = 'refused' WHERE status = 'turned_away'")
    op.drop_constraint(op.f("ck_gate_visits_status"), "gate_visits", schema="colony", type_="check")
    op.create_check_constraint(
        op.f("ck_gate_visits_status"), "gate_visits", OLD_VISIT_STATUSES, schema="colony"
    )
    op.drop_column("gate_visits", "asked_at", schema="colony")
