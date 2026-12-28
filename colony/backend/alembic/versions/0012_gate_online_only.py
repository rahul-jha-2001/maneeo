"""The gate works only with internet: the server writes the time of every step.

Revision ID: 0012_gate_online_only
Revises: 0011_cover_parking_attendance
"""

import sqlalchemy as sa

from alembic import op

revision = "0012_gate_online_only"
down_revision = "0011_cover_parking_attendance"
branch_labels = None
depends_on = None

FACTS = ("society_id", "gate_id", "kind", "party_size", "arrived_at")
PROTECT = """
CREATE OR REPLACE FUNCTION colony.protect_gate_visit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF ({new}) IS DISTINCT FROM ({old}) THEN
    RAISE EXCEPTION 'gate visit facts cannot be changed';
  END IF;
  IF OLD.purged_at IS NOT NULL AND NEW.purged_at IS DISTINCT FROM OLD.purged_at THEN
    RAISE EXCEPTION 'purged_at cannot be changed';
  END IF;
  IF (NEW.visitor_name, NEW.visitor_phone, NEW.vehicle_number, NEW.company)
     IS DISTINCT FROM (OLD.visitor_name, OLD.visitor_phone, OLD.vehicle_number, OLD.company)
     OR (OLD.photo_file_id IS NOT NULL
         AND NEW.photo_file_id IS DISTINCT FROM OLD.photo_file_id) THEN
    IF NOT (OLD.purged_at IS NULL AND NEW.purged_at IS NOT NULL
            AND NEW.visitor_name IS NULL AND NEW.visitor_phone IS NULL
            AND NEW.vehicle_number IS NULL AND NEW.photo_file_id IS NULL) THEN
      RAISE EXCEPTION 'visitor details cannot be edited; add a correction';
    END IF;
  END IF;
  RETURN NEW;
END $$
"""


def _protect(facts: tuple[str, ...]) -> None:
    new, old = (", ".join(f"{row}.{name}" for name in facts) for row in ("NEW", "OLD"))
    op.execute(PROTECT.format(new=new, old=old))


def upgrade() -> None:
    _protect(FACTS)
    op.drop_column("gate_visits", "received_at", schema="colony")
    op.drop_column("gate_visits", "recorded_offline", schema="colony")
    op.drop_constraint(op.f("ck_gate_events_device_seq"), "gate_events", schema="colony")
    op.drop_constraint(
        op.f("uq_gate_events_gate_device_id_device_seq"), "gate_events", schema="colony"
    )
    op.drop_column("gate_events", "device_seq", schema="colony")
    op.drop_column("gate_events", "received_at", schema="colony")
    op.drop_column("guard_shifts", "pin_verified", schema="colony")


def downgrade() -> None:
    """The columns come back; what they held does not, and old steps get made-up numbers."""
    now, true, false = sa.text("now()"), sa.true(), sa.false()
    time = sa.DateTime(timezone=True)

    def add(table: str, name: str, kind: sa.types.TypeEngine[object], default: object) -> None:
        op.add_column(
            table,
            sa.Column(name, kind, nullable=False, server_default=default),
            schema="colony",
        )

    add("guard_shifts", "pin_verified", sa.Boolean(), true)
    op.alter_column("guard_shifts", "pin_verified", server_default=None, schema="colony")
    add("gate_events", "received_at", time, now)
    op.add_column("gate_events", sa.Column("device_seq", sa.BigInteger()), schema="colony")
    op.execute("ALTER TABLE colony.gate_events DISABLE TRIGGER gate_events_permanent")
    op.execute(
        "UPDATE colony.gate_events e SET device_seq = n.seq FROM (SELECT id, row_number() OVER "
        "(PARTITION BY gate_device_id ORDER BY occurred_at, id) AS seq FROM colony.gate_events "
        "WHERE gate_device_id IS NOT NULL) n WHERE n.id = e.id"
    )
    op.execute("ALTER TABLE colony.gate_events ENABLE TRIGGER gate_events_permanent")
    op.create_unique_constraint(
        op.f("uq_gate_events_gate_device_id_device_seq"),
        "gate_events",
        ["gate_device_id", "device_seq"],
        schema="colony",
    )
    op.create_check_constraint(
        op.f("ck_gate_events_device_seq"),
        "gate_events",
        "(gate_device_id IS NULL) = (device_seq IS NULL)",
        schema="colony",
    )
    add("gate_visits", "received_at", time, now)
    add("gate_visits", "recorded_offline", sa.Boolean(), false)
    op.alter_column("gate_visits", "recorded_offline", server_default=None, schema="colony")
    _protect((*FACTS, "received_at", "recorded_offline"))
