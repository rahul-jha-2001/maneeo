import uuid
from datetime import date, datetime
from typing import Any

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    ForeignKey,
    Index,
    UniqueConstraint,
    Uuid,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import (
    Base,
    CreatedMixin,
    UUIDPrimaryKeyMixin,
    in_society,
    one_of,
    utc_now,
)

# Money is always whole paise.


class BillingSettings(Base):
    __tablename__ = "billing_settings"
    __table_args__ = (CheckConstraint("late_fee_paise >= 0", name="late_fee"),)

    society_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("colony.societies.id"), primary_key=True
    )
    late_fee_paise: Mapped[int] = mapped_column(BigInteger, default=0)
    how_to_pay: Mapped[str | None]


class ChargeHead(Base, UUIDPrimaryKeyMixin):
    """'Maintenance', 'Water', 'Parking'."""

    __tablename__ = "charge_heads"
    __table_args__ = (
        one_of("basis", "per_flat", "per_sqft", "chosen_flats"),
        CheckConstraint("rate_paise >= 0", name="rate"),
        UniqueConstraint("society_id", "name"),
        UniqueConstraint("society_id", "id"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    name: Mapped[str]
    basis: Mapped[str]
    rate_paise: Mapped[int] = mapped_column(BigInteger)
    is_active: Mapped[bool] = mapped_column(default=True)


class FlatCharge(Base):
    """A flat's own amount for a charge, or that a chosen-flats charge applies to it."""

    __tablename__ = "flat_charges"
    __table_args__ = (
        in_society("flat_charges", "flat_id", "flats"),
        in_society("flat_charges", "charge_head_id", "charge_heads"),
        CheckConstraint("amount_paise >= 0", name="amount"),
    )

    society_id: Mapped[uuid.UUID]
    flat_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    charge_head_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    amount_paise: Mapped[int] = mapped_column(BigInteger)


class BillSchedule(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """Bills that go out by themselves every month until stopped."""

    __tablename__ = "bill_schedules"
    __table_args__ = (
        UniqueConstraint("society_id", "id"),
        CheckConstraint("extract(day FROM next_month) = 1", name="next_month"),
        CheckConstraint("issue_day >= 1 AND due_day <= 28 AND issue_day <= due_day", name="days"),
        CheckConstraint("cardinality(charge_head_ids) > 0", name="charges"),
        Index("ix_bill_schedules_next", "next_month", postgresql_where=text("stopped_at IS NULL")),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    charge_head_ids: Mapped[list[uuid.UUID]] = mapped_column(ARRAY(Uuid))
    audience: Mapped[dict[str, Any]]  # schemas.Audience
    issue_day: Mapped[int]
    due_day: Mapped[int]
    next_month: Mapped[date]
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    stopped_at: Mapped[datetime | None]


class BillRun(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """Bills published together: some charges, for one month. The charges are kept here so
    that a flat's bill can be issued again."""

    __tablename__ = "bill_runs"
    __table_args__ = (
        UniqueConstraint("society_id", "id"),
        UniqueConstraint("schedule_id", "month"),
        in_society("bill_runs", "schedule_id", "bill_schedules"),
        CheckConstraint("extract(day FROM month) = 1", name="month"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    schedule_id: Mapped[uuid.UUID | None]
    charge_head_ids: Mapped[list[uuid.UUID]] = mapped_column(ARRAY(Uuid))
    month: Mapped[date]
    due_on: Mapped[date]
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))


class Bill(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """Never edited after issue; a wrong bill is cancelled and issued again."""

    __tablename__ = "bills"
    __table_args__ = (
        in_society("bills", "flat_id", "flats"),
        in_society("bills", "run_id", "bill_runs"),
        one_of("kind", "monthly", "opening_balance"),
        UniqueConstraint("society_id", "number"),
        UniqueConstraint("society_id", "id"),
        CheckConstraint("total_paise > 0", name="total"),
        CheckConstraint("(kind = 'monthly') = (run_id IS NOT NULL)", name="run"),
        CheckConstraint("(cancelled_at IS NULL) = (cancel_reason IS NULL)", name="cancelled"),
        Index(
            "uq_bills_run_flat",
            "run_id",
            "flat_id",
            unique=True,
            postgresql_where=text("cancelled_at IS NULL"),
        ),
        Index(
            "uq_bills_opening",
            "flat_id",
            unique=True,
            postgresql_where=text("cancelled_at IS NULL AND kind = 'opening_balance'"),
        ),
        Index("ix_bills_flat", "society_id", "flat_id", "due_on"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID]
    run_id: Mapped[uuid.UUID | None]
    number: Mapped[int] = mapped_column(BigInteger)
    kind: Mapped[str]
    billed_to_name: Mapped[str]
    issued_on: Mapped[date]
    due_on: Mapped[date]
    total_paise: Mapped[int] = mapped_column(BigInteger)
    cancelled_at: Mapped[datetime | None]
    cancel_reason: Mapped[str | None]


class BillLine(Base, UUIDPrimaryKeyMixin):
    """The database refuses updates and deletes."""

    __tablename__ = "bill_lines"
    __table_args__ = (
        in_society("bill_lines", "bill_id", "bills"),
        in_society("bill_lines", "charge_head_id", "charge_heads"),
        in_society("bill_lines", "late_fee_for_bill_id", "bills"),
        one_of("kind", "charge", "late_fee", "opening_balance"),
        CheckConstraint("quantity > 0 AND rate_paise >= 0", name="positive"),
        CheckConstraint("amount_paise = quantity * rate_paise", name="amount"),
        CheckConstraint("(kind = 'late_fee') = (late_fee_for_bill_id IS NOT NULL)", name="late"),
        Index("ix_bill_lines_bill", "bill_id"),
        Index("ix_bill_lines_late", "late_fee_for_bill_id"),
    )

    society_id: Mapped[uuid.UUID]
    bill_id: Mapped[uuid.UUID]
    charge_head_id: Mapped[uuid.UUID | None]
    kind: Mapped[str]
    label: Mapped[str]
    quantity: Mapped[int] = mapped_column(default=1)
    rate_paise: Mapped[int] = mapped_column(BigInteger)
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    late_fee_for_bill_id: Mapped[uuid.UUID | None]


class Payment(Base, UUIDPrimaryKeyMixin, CreatedMixin):
    """Money the office received. A mistake is reversed, never deleted."""

    __tablename__ = "payments"
    __table_args__ = (
        in_society("payments", "flat_id", "flats"),
        one_of("method", "cash", "cheque", "bank_transfer", "upi"),
        CheckConstraint("amount_paise > 0", name="amount"),
        CheckConstraint("(reversed_at IS NULL) = (reversal_reason IS NULL)", name="reversed"),
        UniqueConstraint("society_id", "receipt_number"),
        UniqueConstraint("society_id", "id"),
        Index("ix_payments_flat", "society_id", "flat_id", "received_on"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    flat_id: Mapped[uuid.UUID]
    method: Mapped[str]
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    reference: Mapped[str | None]
    received_on: Mapped[date]
    receipt_number: Mapped[int] = mapped_column(BigInteger)
    recorded_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    reversed_at: Mapped[datetime | None]
    reversal_reason: Mapped[str | None]
    reversed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("colony.users.id"))


class PaymentBill(Base):
    """How much of a payment went to a bill. Stored once and never moved; reversing the
    payment or cancelling the bill takes the rows away."""

    __tablename__ = "payment_bills"
    __table_args__ = (
        in_society("payment_bills", "payment_id", "payments"),
        in_society("payment_bills", "bill_id", "bills"),
        CheckConstraint("amount_paise > 0", name="amount"),
        Index("ix_payment_bills_bill", "bill_id"),
    )

    society_id: Mapped[uuid.UUID]
    payment_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    bill_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    amount_paise: Mapped[int] = mapped_column(BigInteger)


class Expense(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "expenses"
    __table_args__ = (
        in_society("expenses", "file_id", "files"),
        CheckConstraint("amount_paise > 0", name="amount"),
        CheckConstraint("(cancelled_at IS NULL) = (cancel_reason IS NULL)", name="cancelled"),
        Index("ix_expenses_date", "society_id", "spent_on"),
    )

    society_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.societies.id"))
    spent_on: Mapped[date]
    category: Mapped[str]
    payee: Mapped[str]
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    note: Mapped[str | None]
    file_id: Mapped[uuid.UUID | None]
    recorded_by_user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("colony.users.id"))
    created_at: Mapped[datetime] = mapped_column(default=utc_now)
    cancelled_at: Mapped[datetime | None]
    cancel_reason: Mapped[str | None]
