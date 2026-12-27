"""Which bills each payment paid, parking slots and staff attendance.

Revision ID: 0011_cover_parking_attendance
Revises: 0010_flats_and_people
"""

import sqlalchemy as sa

from alembic import op

revision = "0011_cover_parking_attendance"
down_revision = "0010_flats_and_people"
branch_labels = None
depends_on = None

# What the app showed until now: each flat's money pays its oldest bills first. A bill and a
# payment are each a stretch of the flat's running total; they are linked where those overlap.
FILL_PAYMENT_BILLS = """
INSERT INTO colony.payment_bills (society_id, payment_id, bill_id, amount_paise)
SELECT b.society_id, p.id, b.id,
       LEAST(b.upto, p.upto) - GREATEST(b.upto - b.total_paise, p.upto - p.amount_paise)
FROM (
    SELECT society_id, flat_id, id, total_paise,
           SUM(total_paise) OVER (PARTITION BY society_id, flat_id ORDER BY due_on, number) AS upto
    FROM colony.bills WHERE cancelled_at IS NULL
) b
JOIN (
    SELECT society_id, flat_id, id, amount_paise,
           SUM(amount_paise) OVER (
               PARTITION BY society_id, flat_id ORDER BY received_on, receipt_number
           ) AS upto
    FROM colony.payments WHERE reversed_at IS NULL
) p ON p.society_id = b.society_id AND p.flat_id = b.flat_id
WHERE LEAST(b.upto, p.upto) > GREATEST(b.upto - b.total_paise, p.upto - p.amount_paise)
"""


def _society_fk(table: str, column: str, target: str) -> sa.ForeignKeyConstraint:
    return sa.ForeignKeyConstraint(
        ["society_id", column],
        [f"colony.{target}.society_id", f"colony.{target}.id"],
        name=f"fk_{table}_{column}",
    )


def upgrade() -> None:
    op.create_table(
        "payment_bills",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("payment_id", sa.UUID(), nullable=False),
        sa.Column("bill_id", sa.UUID(), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.CheckConstraint("amount_paise > 0", name=op.f("ck_payment_bills_amount")),
        _society_fk("payment_bills", "payment_id", "payments"),
        _society_fk("payment_bills", "bill_id", "bills"),
        sa.PrimaryKeyConstraint("payment_id", "bill_id", name=op.f("pk_payment_bills")),
        schema="colony",
    )
    op.create_index("ix_payment_bills_bill", "payment_bills", ["bill_id"], schema="colony")
    op.execute(FILL_PAYMENT_BILLS)

    op.create_table(
        "parking_slots",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("flat_id", sa.UUID(), nullable=True),
        sa.Column("number", sa.Text(), nullable=False),
        sa.Column("kind", sa.Text(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "kind IN ('car', 'two_wheeler', 'any')", name=op.f("ck_parking_slots_kind")
        ),
        sa.CheckConstraint("is_active OR flat_id IS NULL", name=op.f("ck_parking_slots_in_use")),
        sa.ForeignKeyConstraint(
            ["society_id"],
            ["colony.societies.id"],
            name=op.f("fk_parking_slots_society_id_societies"),
        ),
        _society_fk("parking_slots", "flat_id", "flats"),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_parking_slots")),
        sa.UniqueConstraint("society_id", "number", name=op.f("uq_parking_slots_society_id_number")),
        schema="colony",
    )
    op.create_index(
        "ix_parking_slots_flat", "parking_slots", ["society_id", "flat_id"], schema="colony"
    )

    op.create_table(
        "staff_attendance",
        sa.Column("society_id", sa.UUID(), nullable=False),
        sa.Column("role_id", sa.UUID(), nullable=False),
        sa.Column("work_date", sa.Date(), nullable=False),
        sa.Column("came_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("left_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("marked_by_user_id", sa.UUID(), nullable=False),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("left_at >= came_at", name=op.f("ck_staff_attendance_times")),
        sa.CheckConstraint(
            "came_at IS NOT NULL OR left_at IS NULL",
            name=op.f("ck_staff_attendance_came_first"),
        ),
        sa.ForeignKeyConstraint(
            ["marked_by_user_id"],
            ["colony.users.id"],
            name=op.f("fk_staff_attendance_marked_by_user_id_users"),
        ),
        sa.ForeignKeyConstraint(
            ["society_id"],
            ["colony.societies.id"],
            name=op.f("fk_staff_attendance_society_id_societies"),
        ),
        _society_fk("staff_attendance", "role_id", "society_roles"),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_staff_attendance")),
        sa.UniqueConstraint(
            "role_id", "work_date", name=op.f("uq_staff_attendance_role_id_work_date")
        ),
        schema="colony",
    )
    op.create_index(
        "ix_staff_attendance_day",
        "staff_attendance",
        ["society_id", "work_date"],
        schema="colony",
    )


def downgrade() -> None:
    for table in ("staff_attendance", "parking_slots", "payment_bills"):
        op.drop_table(table, schema="colony")
