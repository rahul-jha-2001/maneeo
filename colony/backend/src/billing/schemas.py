from datetime import date, datetime
from typing import Annotated, Literal, Self
from uuid import UUID

from pydantic import Field, model_validator

from src.shared.schemas import ApiIn, ApiOut, LongText, Name, PhotoLink, ShortText

Basis = Literal["per_flat", "per_sqft", "chosen_flats"]
Method = Literal["cash", "cheque", "bank_transfer", "upi"]
# Up to one crore rupees, far above any real bill, so a slip of the finger is refused.
Paise = Annotated[int, Field(ge=0, le=1_000_000_000)]
PositivePaise = Annotated[int, Field(ge=1, le=1_000_000_000)]


class BillingSettingsIO(ApiIn):
    late_fee_paise: Paise = 0
    how_to_pay: LongText | None = None  # shown to residents: UPI id, bank details, timings


class ChargeHeadIn(ApiIn):
    name: Name
    basis: Basis
    rate_paise: Paise


class ChargeHeadPatch(ApiIn):
    name: Name | None = None
    rate_paise: Paise | None = None
    is_active: bool | None = None


class FlatAmount(ApiOut):
    flat_id: UUID
    flat: str
    amount_paise: int


class ChargeHeadOut(ApiOut):
    id: UUID
    name: str
    basis: Basis
    rate_paise: int
    is_active: bool
    flats: list[FlatAmount]  # own amounts; for chosen_flats, the flats it applies to


class FlatAmountIn(ApiIn):
    amount_paise: Paise | None  # null: back to the normal rate, or no longer chosen


class LineOut(ApiOut):
    label: str
    kind: Literal["charge", "late_fee", "opening_balance"]
    quantity: int
    rate_paise: int
    amount_paise: int


ChargeIds = Annotated[list[UUID], Field(min_length=1, max_length=50)]


FlatIds = Annotated[list[UUID], Field(max_length=5000)]


class Audience(ApiIn):
    """Everyone, whole blocks or chosen flats. Flats can be added to blocks and left out."""

    scope: Literal["all", "blocks", "flats"] = "all"
    block_ids: Annotated[list[UUID], Field(max_length=500)] = []
    flat_ids: FlatIds = []
    excluded_flat_ids: FlatIds = []

    @model_validator(mode="after")
    def matches_scope(self) -> Self:
        if self.scope != "blocks" and self.block_ids:
            raise ValueError("block_ids are for scope blocks")
        if self.scope == "all" and self.flat_ids:
            raise ValueError("everyone is already included")
        if self.scope == "blocks" and not self.block_ids:
            raise ValueError("choose a block")
        if self.scope == "flats" and not self.flat_ids:
            raise ValueError("choose a flat")
        return self


class BillableFlat(ApiOut):
    flat_id: UUID
    flat: str
    block_id: UUID | None
    block: str


class RunIn(ApiIn):
    charge_ids: ChargeIds
    who: Audience = Audience()
    month: date  # its first day
    due_on: date


class RunPublish(RunIn):
    expected_total_paise: int  # from the preview; refused if anything changed since


class PreviewBill(ApiOut):
    flat_id: UUID
    flat: str
    billed_to: str
    lines: list[LineOut]
    total_paise: int


class PreviewProblem(ApiOut):
    flat_id: UUID
    flat: str
    code: Literal["no_area", "no_charges"]
    charge: str | None


class RunPreview(ApiOut):
    """Problems with code no_area stop publishing; no_charges is only a warning."""

    bills: list[PreviewBill]
    problems: list[PreviewProblem]
    total_paise: int


class ScheduleIn(ApiIn):
    """Bills for these charges, every month from the first one."""

    charge_ids: ChargeIds
    who: Audience = Audience()
    first_month: date  # its first day
    issue_day: int = Field(ge=1, le=28)
    due_day: int = Field(ge=1, le=28)


class ScheduleStart(ScheduleIn):
    expected_total_paise: int  # from the preview


class SchedulePatch(ApiIn):
    who: Audience


class ScheduleOut(ApiOut):
    id: UUID
    charges: list[str]
    who: Audience
    bills: int  # flats that would get a bill now
    issue_day: int
    due_day: int
    next_issue_on: date
    total_paise: int  # what the next bills come to with the charges as they are now
    problems: list[PreviewProblem]


class RunOut(ApiOut):
    id: UUID
    charges: list[str]
    is_recurring: bool
    month: date
    due_on: date
    bills: int
    total_paise: int
    paid_paise: int


class RunBill(ApiOut):
    id: UUID
    flat_id: UUID
    flat: str
    number: int
    total_paise: int
    paid_paise: int


class OpeningBalanceIn(ApiIn):
    amount_paise: PositivePaise
    due_on: date


class ReissueIn(ApiIn):
    flat_id: UUID


class ReasonIn(ApiIn):
    reason: ShortText


class CoveredBill(ApiOut):
    bill_id: UUID
    number: int
    amount_paise: int


class CoveringPayment(ApiOut):
    payment_id: UUID
    receipt_number: int
    amount_paise: int  # the part of the payment that went to this bill
    received_on: date


class BillOut(ApiOut):
    id: UUID
    number: int
    kind: Literal["monthly", "opening_balance"]
    month: date | None
    issued_on: date
    due_on: date
    billed_to: str | None  # for the office only
    total_paise: int
    paid_paise: int
    is_overdue: bool
    cancelled_at: datetime | None
    cancel_reason: str | None
    lines: list[LineOut]
    payments: list[CoveringPayment]  # oldest first


class PaymentIn(ApiIn):
    id: UUID  # made by the sender; sending it again returns the saved payment
    flat_id: UUID
    method: Method
    amount_paise: PositivePaise
    reference: ShortText | None = None  # required unless cash
    received_on: date


class PaymentOut(ApiOut):
    id: UUID
    receipt_number: int
    flat_id: UUID
    flat: str
    method: Method
    amount_paise: int
    reference: str | None
    received_on: date
    recorded_by: str | None  # for the office only
    reversed_at: datetime | None
    reversal_reason: str | None
    bills: list[CoveredBill]  # what it paid for, oldest first


class FlatDues(ApiOut):
    flat_id: UUID
    flat: str
    due_paise: int
    credit_paise: int
    bills: list[BillOut]
    payments: list[PaymentOut]
    how_to_pay: str | None


class DuesRow(ApiOut):
    flat_id: UUID
    flat: str
    billed_paise: int
    paid_paise: int
    due_paise: int
    credit_paise: int
    overdue_since: date | None


class DuesList(ApiOut):
    due_paise: int
    overdue_flats: int
    rows: list[DuesRow]


class ExpenseIn(ApiIn):
    id: UUID
    spent_on: date
    category: Name
    payee: Name
    amount_paise: PositivePaise
    note: LongText | None = None
    photo_id: UUID | None = None


class ExpenseOut(ApiOut):
    id: UUID
    spent_on: date
    category: str
    payee: str
    amount_paise: int
    note: str | None
    photo: PhotoLink | None
    recorded_by: str
    cancelled_at: datetime | None
    cancel_reason: str | None


class ExpenseList(ApiOut):
    total_paise: int
    items: list[ExpenseOut]
