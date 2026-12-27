"""Bills are made from chosen charges, once or every month

Revision ID: 0008_monthly_bills
Revises: 0007_photo_always_required
"""

import sqlalchemy as sa
from alembic import op

revision = "0008_monthly_bills"
down_revision = "0007_photo_always_required"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "bill_schedules",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("charge_head_ids", sa.ARRAY(sa.UUID()), nullable=False),
        sa.Column("issue_day", sa.Integer(), nullable=False),
        sa.Column("due_day", sa.Integer(), nullable=False),
        sa.Column("next_month", sa.Date(), nullable=False),
        sa.Column("created_by_user_id", sa.UUID(), nullable=False),
        sa.Column("stopped_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "extract(day FROM next_month) = 1", name=op.f("ck_bill_schedules_next_month")
        ),
        sa.CheckConstraint(
            "issue_day >= 1 AND due_day <= 28 AND issue_day <= due_day",
            name=op.f("ck_bill_schedules_days"),
        ),
        sa.CheckConstraint(
            "cardinality(charge_head_ids) > 0", name=op.f("ck_bill_schedules_charges")
        ),
        sa.ForeignKeyConstraint(
            ["society_id"],
            ["colony.societies.id"],
            name=op.f("fk_bill_schedules_society_id_societies"),
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["colony.users.id"],
            name=op.f("fk_bill_schedules_created_by_user_id_users"),
        ),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_bill_schedules")),
        sa.UniqueConstraint("society_id", "id", name=op.f("uq_bill_schedules_society_id_id")),
        schema="colony",
    )
    op.create_index(
        "ix_bill_schedules_next",
        "bill_schedules",
        ["next_month"],
        schema="colony",
        postgresql_where=sa.text("stopped_at IS NULL"),
    )
    op.add_column("bill_runs", sa.Column("schedule_id", sa.UUID(), nullable=True), schema="colony")
    op.add_column(
        "bill_runs",
        sa.Column("charge_head_ids", sa.ARRAY(sa.UUID()), nullable=True),
        schema="colony",
    )
    op.execute(
        "UPDATE colony.bill_runs r SET charge_head_ids = ARRAY("
        "SELECT DISTINCT l.charge_head_id FROM colony.bill_lines l "
        "JOIN colony.bills b ON b.id = l.bill_id "
        "WHERE b.run_id = r.id AND l.charge_head_id IS NOT NULL)"
    )
    op.alter_column("bill_runs", "charge_head_ids", nullable=False, schema="colony")
    op.create_foreign_key(
        "fk_bill_runs_schedule_id",
        "bill_runs",
        "bill_schedules",
        ["society_id", "schedule_id"],
        ["society_id", "id"],
        source_schema="colony",
        referent_schema="colony",
    )
    op.drop_constraint(op.f("uq_bill_runs_society_id_month"), "bill_runs", schema="colony")
    op.create_unique_constraint(
        op.f("uq_bill_runs_schedule_id_month"),
        "bill_runs",
        ["schedule_id", "month"],
        schema="colony",
    )


def downgrade() -> None:
    """Fails, and changes nothing, once a month has more than one set of bills."""
    op.create_unique_constraint(
        op.f("uq_bill_runs_society_id_month"), "bill_runs", ["society_id", "month"], schema="colony"
    )
    op.drop_constraint(op.f("uq_bill_runs_schedule_id_month"), "bill_runs", schema="colony")
    op.drop_constraint("fk_bill_runs_schedule_id", "bill_runs", schema="colony")
    op.drop_column("bill_runs", "charge_head_ids", schema="colony")
    op.drop_column("bill_runs", "schedule_id", schema="colony")
    op.drop_index("ix_bill_schedules_next", table_name="bill_schedules", schema="colony")
    op.drop_table("bill_schedules", schema="colony")
