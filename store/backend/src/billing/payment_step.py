"""Payment side of a completed sale: method validation and settlement row.

The caller owns the transaction. ``validate_settlement`` runs before any stock
change; ``record_settlement`` creates the settlement and completes the bill.
"""

import uuid
from datetime import datetime
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill, BillSettlement
from src.billing.schemas import (
    CashCheckoutRequest,
    CheckoutRequest,
    CreditCheckoutRequest,
    UpiCheckoutRequest,
)
from src.customers.models import Customer
from src.payments.models import StorePaymentProfile
from src.shared.errors import (
    CashReceivedTooLowException,
    InvalidCheckoutException,
    InvalidCreditDueDateException,
    UpiNotConfiguredException,
)
from src.shared.models import utc_now


async def validate_settlement(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    request: CheckoutRequest,
    total_paise: int,
    customer: Customer | None,
    payment_profile: StorePaymentProfile | None = None,
) -> None:
    if isinstance(request, CashCheckoutRequest):
        if request.amount_tendered_paise < total_paise:
            raise CashReceivedTooLowException(
                message="Amount tendered is less than bill total",
                details={
                    "bill_total_paise": total_paise,
                    "amount_tendered_paise": request.amount_tendered_paise,
                },
            )
    elif isinstance(request, UpiCheckoutRequest):
        profile = payment_profile
        if profile is None:
            profile = await db.scalar(
                select(StorePaymentProfile).where(StorePaymentProfile.store_id == store_id)
            )
        if not profile or not profile.upi_vpa or not profile.upi_payee_name:
            raise UpiNotConfiguredException("Store UPI payment profile is not configured")
    elif isinstance(request, CreditCheckoutRequest):
        if customer is None:
            raise InvalidCheckoutException("Customer is required for credit checkout")
        if request.credit_due_date is not None:
            kolkata_today = datetime.now(ZoneInfo("Asia/Kolkata")).date()
            if request.credit_due_date < kolkata_today:
                raise InvalidCreditDueDateException("Credit due date cannot be in the past")
    else:
        raise InvalidCheckoutException("Unsupported checkout method")


async def record_settlement(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    actor_user_id: uuid.UUID,
    bill: Bill,
    request: CheckoutRequest,
    customer: Customer | None,
    total_paise: int | None = None,
) -> BillSettlement:
    if total_paise is None:
        total_paise = sum(item.line_total_paise for item in bill.lines)

    if isinstance(request, CashCheckoutRequest):
        amount_tendered = request.amount_tendered_paise
        change_due = amount_tendered - total_paise
        status = "paid"
        upi_conf = None
        upi_ref = None
        credit_date = None
        note = None
    elif isinstance(request, UpiCheckoutRequest):
        amount_tendered = total_paise
        change_due = 0
        status = "paid"
        upi_conf = "manual"
        upi_ref = request.upi_reference.strip()
        credit_date = None
        note = None
    elif isinstance(request, CreditCheckoutRequest):
        amount_tendered = 0
        change_due = 0
        status = "outstanding"
        upi_conf = None
        upi_ref = None
        credit_date = request.credit_due_date
        note = request.note
    else:
        raise InvalidCheckoutException("Unsupported checkout method")

    settlement = BillSettlement(
        store_id=store_id,
        bill_id=bill.id,
        method=request.method,
        status=status,
        amount_due_paise=total_paise,
        amount_tendered_paise=amount_tendered,
        change_due_paise=change_due,
        customer_id=customer.id if customer else None,
        upi_confirmation=upi_conf,
        upi_reference=upi_ref,
        credit_due_date=credit_date,
        note=note,
        recorded_by_user_id=actor_user_id,
    )
    db.add(settlement)

    now = utc_now()
    bill.total_paise = total_paise
    bill.status = "completed"
    bill.completed_at = now
    bill.version += 1
    bill.updated_at = now
    await db.flush()

    # Wire in-memory relationships for response serialization.
    settlement.customer = customer
    bill.settlement = settlement
    return settlement
