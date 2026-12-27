"""billing

Revision ID: 0005_billing
Revises: 0004_chat
Create Date: 2026-12-27 18:58:00.647314

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0005_billing'
down_revision: Union[str, Sequence[str], None] = '0004_chat'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


# An issued bill or a saved payment stays as written. The only allowed change is
# cancelling it, once.
PROTECT_MONEY = """
CREATE FUNCTION colony.protect_money() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  allowed text[] := CASE TG_TABLE_NAME
    WHEN 'payments' THEN ARRAY['reversed_at', 'reversal_reason', 'reversed_by_user_id']
    ELSE ARRAY['cancelled_at', 'cancel_reason'] END;
BEGIN
  IF to_jsonb(OLD) ->> allowed[1] IS NOT NULL
     OR to_jsonb(NEW) - allowed <> to_jsonb(OLD) - allowed THEN
    RAISE EXCEPTION '% records cannot be changed, only cancelled once', TG_TABLE_NAME;
  END IF;
  RETURN NEW;
END $$;
"""
# Checked when the change is saved, once the bill and all its lines are in.
CHECK_TOTAL = """
CREATE FUNCTION colony.check_bill_total() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  bill uuid := (to_jsonb(NEW) ->> TG_ARGV[0])::uuid;
BEGIN
  IF (SELECT total_paise FROM colony.bills WHERE id = bill) IS DISTINCT FROM
     (SELECT sum(amount_paise) FROM colony.bill_lines WHERE bill_id = bill) THEN
    RAISE EXCEPTION 'bill % does not match its lines', bill;
  END IF;
  RETURN NULL;
END $$;
"""
MONEY_TABLES = ("bills", "payments", "expenses")


def _protect() -> None:
    op.execute(PROTECT_MONEY)
    for table in MONEY_TABLES:
        op.execute(
            f"CREATE TRIGGER {table}_protect BEFORE UPDATE ON colony.{table} "
            "FOR EACH ROW EXECUTE FUNCTION colony.protect_money()"
        )
        op.execute(
            f"CREATE TRIGGER {table}_no_delete BEFORE DELETE ON colony.{table} "
            "FOR EACH ROW EXECUTE FUNCTION colony.refuse_change()"
        )
    op.execute(
        "CREATE TRIGGER bill_lines_permanent BEFORE UPDATE OR DELETE ON colony.bill_lines "
        "FOR EACH ROW EXECUTE FUNCTION colony.refuse_change()"
    )
    op.execute(CHECK_TOTAL)
    for table, key in (("bills", "id"), ("bill_lines", "bill_id")):
        op.execute(
            f"CREATE CONSTRAINT TRIGGER {table}_total AFTER INSERT ON colony.{table} "
            "DEFERRABLE INITIALLY DEFERRED "
            f"FOR EACH ROW EXECUTE FUNCTION colony.check_bill_total('{key}')"
        )


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table('bill_runs',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('month', sa.Date(), nullable=False),
    sa.Column('due_on', sa.Date(), nullable=False),
    sa.Column('created_by_user_id', sa.UUID(), nullable=False),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint('extract(day FROM month) = 1', name=op.f('ck_bill_runs_month')),
    sa.ForeignKeyConstraint(['created_by_user_id'], ['colony.users.id'], name=op.f('fk_bill_runs_created_by_user_id_users')),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_bill_runs_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_bill_runs')),
    sa.UniqueConstraint('society_id', 'id', name=op.f('uq_bill_runs_society_id_id')),
    sa.UniqueConstraint('society_id', 'month', name=op.f('uq_bill_runs_society_id_month')),
    schema='colony'
    )
    op.create_table('billing_settings',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('late_fee_paise', sa.BigInteger(), nullable=False),
    sa.Column('how_to_pay', sa.Text(), nullable=True),
    sa.CheckConstraint('late_fee_paise >= 0', name=op.f('ck_billing_settings_late_fee')),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_billing_settings_society_id_societies')),
    sa.PrimaryKeyConstraint('society_id', name=op.f('pk_billing_settings')),
    schema='colony'
    )
    op.create_table('charge_heads',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('name', sa.Text(), nullable=False),
    sa.Column('basis', sa.Text(), nullable=False),
    sa.Column('rate_paise', sa.BigInteger(), nullable=False),
    sa.Column('is_active', sa.Boolean(), nullable=False),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.CheckConstraint("basis IN ('per_flat', 'per_sqft', 'chosen_flats')", name=op.f('ck_charge_heads_basis')),
    sa.CheckConstraint('rate_paise >= 0', name=op.f('ck_charge_heads_rate')),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_charge_heads_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_charge_heads')),
    sa.UniqueConstraint('society_id', 'id', name=op.f('uq_charge_heads_society_id_id')),
    sa.UniqueConstraint('society_id', 'name', name=op.f('uq_charge_heads_society_id_name')),
    schema='colony'
    )
    op.create_table('expenses',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('spent_on', sa.Date(), nullable=False),
    sa.Column('category', sa.Text(), nullable=False),
    sa.Column('payee', sa.Text(), nullable=False),
    sa.Column('amount_paise', sa.BigInteger(), nullable=False),
    sa.Column('note', sa.Text(), nullable=True),
    sa.Column('file_id', sa.UUID(), nullable=True),
    sa.Column('recorded_by_user_id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.Column('cancelled_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('cancel_reason', sa.Text(), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.CheckConstraint('(cancelled_at IS NULL) = (cancel_reason IS NULL)', name=op.f('ck_expenses_cancelled')),
    sa.CheckConstraint('amount_paise > 0', name=op.f('ck_expenses_amount')),
    sa.ForeignKeyConstraint(['recorded_by_user_id'], ['colony.users.id'], name=op.f('fk_expenses_recorded_by_user_id_users')),
    sa.ForeignKeyConstraint(['society_id', 'file_id'], ['colony.files.society_id', 'colony.files.id'], name='fk_expenses_file_id'),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_expenses_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_expenses')),
    schema='colony'
    )
    op.create_index('ix_expenses_date', 'expenses', ['society_id', 'spent_on'], unique=False, schema='colony')
    op.create_table('bills',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('flat_id', sa.UUID(), nullable=False),
    sa.Column('run_id', sa.UUID(), nullable=True),
    sa.Column('number', sa.BigInteger(), nullable=False),
    sa.Column('kind', sa.Text(), nullable=False),
    sa.Column('billed_to_name', sa.Text(), nullable=False),
    sa.Column('issued_on', sa.Date(), nullable=False),
    sa.Column('due_on', sa.Date(), nullable=False),
    sa.Column('total_paise', sa.BigInteger(), nullable=False),
    sa.Column('cancelled_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('cancel_reason', sa.Text(), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint("(kind = 'monthly') = (run_id IS NOT NULL)", name=op.f('ck_bills_run')),
    sa.CheckConstraint("kind IN ('monthly', 'opening_balance')", name=op.f('ck_bills_kind')),
    sa.CheckConstraint('(cancelled_at IS NULL) = (cancel_reason IS NULL)', name=op.f('ck_bills_cancelled')),
    sa.CheckConstraint('total_paise > 0', name=op.f('ck_bills_total')),
    sa.ForeignKeyConstraint(['society_id', 'flat_id'], ['colony.flats.society_id', 'colony.flats.id'], name='fk_bills_flat_id'),
    sa.ForeignKeyConstraint(['society_id', 'run_id'], ['colony.bill_runs.society_id', 'colony.bill_runs.id'], name='fk_bills_run_id'),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_bills_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_bills')),
    sa.UniqueConstraint('society_id', 'id', name=op.f('uq_bills_society_id_id')),
    sa.UniqueConstraint('society_id', 'number', name=op.f('uq_bills_society_id_number')),
    schema='colony'
    )
    op.create_index('ix_bills_flat', 'bills', ['society_id', 'flat_id', 'due_on'], unique=False, schema='colony')
    op.create_index('uq_bills_opening', 'bills', ['flat_id'], unique=True, schema='colony', postgresql_where=sa.text("cancelled_at IS NULL AND kind = 'opening_balance'"))
    op.create_index('uq_bills_run_flat', 'bills', ['run_id', 'flat_id'], unique=True, schema='colony', postgresql_where=sa.text('cancelled_at IS NULL'))
    op.create_table('flat_charges',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('flat_id', sa.UUID(), nullable=False),
    sa.Column('charge_head_id', sa.UUID(), nullable=False),
    sa.Column('amount_paise', sa.BigInteger(), nullable=False),
    sa.CheckConstraint('amount_paise >= 0', name=op.f('ck_flat_charges_amount')),
    sa.ForeignKeyConstraint(['society_id', 'charge_head_id'], ['colony.charge_heads.society_id', 'colony.charge_heads.id'], name='fk_flat_charges_charge_head_id'),
    sa.ForeignKeyConstraint(['society_id', 'flat_id'], ['colony.flats.society_id', 'colony.flats.id'], name='fk_flat_charges_flat_id'),
    sa.PrimaryKeyConstraint('flat_id', 'charge_head_id', name=op.f('pk_flat_charges')),
    schema='colony'
    )
    op.create_table('payments',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('flat_id', sa.UUID(), nullable=False),
    sa.Column('method', sa.Text(), nullable=False),
    sa.Column('amount_paise', sa.BigInteger(), nullable=False),
    sa.Column('reference', sa.Text(), nullable=True),
    sa.Column('received_on', sa.Date(), nullable=False),
    sa.Column('receipt_number', sa.BigInteger(), nullable=False),
    sa.Column('recorded_by_user_id', sa.UUID(), nullable=False),
    sa.Column('reversed_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('reversal_reason', sa.Text(), nullable=True),
    sa.Column('reversed_by_user_id', sa.UUID(), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
    sa.CheckConstraint("method IN ('cash', 'cheque', 'bank_transfer', 'upi')", name=op.f('ck_payments_method')),
    sa.CheckConstraint('(reversed_at IS NULL) = (reversal_reason IS NULL)', name=op.f('ck_payments_reversed')),
    sa.CheckConstraint('amount_paise > 0', name=op.f('ck_payments_amount')),
    sa.ForeignKeyConstraint(['recorded_by_user_id'], ['colony.users.id'], name=op.f('fk_payments_recorded_by_user_id_users')),
    sa.ForeignKeyConstraint(['reversed_by_user_id'], ['colony.users.id'], name=op.f('fk_payments_reversed_by_user_id_users')),
    sa.ForeignKeyConstraint(['society_id', 'flat_id'], ['colony.flats.society_id', 'colony.flats.id'], name='fk_payments_flat_id'),
    sa.ForeignKeyConstraint(['society_id'], ['colony.societies.id'], name=op.f('fk_payments_society_id_societies')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_payments')),
    sa.UniqueConstraint('society_id', 'id', name=op.f('uq_payments_society_id_id')),
    sa.UniqueConstraint('society_id', 'receipt_number', name=op.f('uq_payments_society_id_receipt_number')),
    schema='colony'
    )
    op.create_index('ix_payments_flat', 'payments', ['society_id', 'flat_id', 'received_on'], unique=False, schema='colony')
    op.create_table('bill_lines',
    sa.Column('society_id', sa.UUID(), nullable=False),
    sa.Column('bill_id', sa.UUID(), nullable=False),
    sa.Column('charge_head_id', sa.UUID(), nullable=True),
    sa.Column('kind', sa.Text(), nullable=False),
    sa.Column('label', sa.Text(), nullable=False),
    sa.Column('quantity', sa.Integer(), nullable=False),
    sa.Column('rate_paise', sa.BigInteger(), nullable=False),
    sa.Column('amount_paise', sa.BigInteger(), nullable=False),
    sa.Column('late_fee_for_bill_id', sa.UUID(), nullable=True),
    sa.Column('id', sa.UUID(), nullable=False),
    sa.CheckConstraint("(kind = 'late_fee') = (late_fee_for_bill_id IS NOT NULL)", name=op.f('ck_bill_lines_late')),
    sa.CheckConstraint("kind IN ('charge', 'late_fee', 'opening_balance')", name=op.f('ck_bill_lines_kind')),
    sa.CheckConstraint('amount_paise = quantity * rate_paise', name=op.f('ck_bill_lines_amount')),
    sa.CheckConstraint('quantity > 0 AND rate_paise >= 0', name=op.f('ck_bill_lines_positive')),
    sa.ForeignKeyConstraint(['society_id', 'bill_id'], ['colony.bills.society_id', 'colony.bills.id'], name='fk_bill_lines_bill_id'),
    sa.ForeignKeyConstraint(['society_id', 'charge_head_id'], ['colony.charge_heads.society_id', 'colony.charge_heads.id'], name='fk_bill_lines_charge_head_id'),
    sa.ForeignKeyConstraint(['society_id', 'late_fee_for_bill_id'], ['colony.bills.society_id', 'colony.bills.id'], name='fk_bill_lines_late_fee_for_bill_id'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_bill_lines')),
    schema='colony'
    )
    op.create_index('ix_bill_lines_bill', 'bill_lines', ['bill_id'], unique=False, schema='colony')
    op.create_index('ix_bill_lines_late', 'bill_lines', ['late_fee_for_bill_id'], unique=False, schema='colony')
    _protect()


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_index('ix_bill_lines_late', table_name='bill_lines', schema='colony')
    op.drop_index('ix_bill_lines_bill', table_name='bill_lines', schema='colony')
    op.drop_table('bill_lines', schema='colony')
    op.drop_index('ix_payments_flat', table_name='payments', schema='colony')
    op.drop_table('payments', schema='colony')
    op.drop_table('flat_charges', schema='colony')
    op.drop_index('uq_bills_run_flat', table_name='bills', schema='colony', postgresql_where=sa.text('cancelled_at IS NULL'))
    op.drop_index('uq_bills_opening', table_name='bills', schema='colony', postgresql_where=sa.text("cancelled_at IS NULL AND kind = 'opening_balance'"))
    op.drop_index('ix_bills_flat', table_name='bills', schema='colony')
    op.drop_table('bills', schema='colony')
    op.drop_index('ix_expenses_date', table_name='expenses', schema='colony')
    op.drop_table('expenses', schema='colony')
    op.drop_table('charge_heads', schema='colony')
    op.drop_table('billing_settings', schema='colony')
    op.drop_table('bill_runs', schema='colony')
    op.execute("DROP FUNCTION colony.protect_money()")
    op.execute("DROP FUNCTION colony.check_bill_total()")
