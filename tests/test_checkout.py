import uuid
from datetime import UTC, date, datetime

import pytest
from pydantic import ValidationError

from src.billing.models import Bill
from src.billing.schemas import (
    CheckoutRequestAdapter,
)
from src.billing.service import _to_bill_response


def test_checkout_schema_validation_and_method_discrimination() -> None:
    # 1. Valid Cash request
    cash_req = CheckoutRequestAdapter.validate_python(
        {"method": "cash", "amount_tendered_paise": 50000, "customer": None}
    )
    assert cash_req.method == "cash"
    assert cash_req.amount_tendered_paise == 50000
    assert cash_req.customer is None

    # 2. Valid Cash with customer
    cash_cust = CheckoutRequestAdapter.validate_python(
        {
            "method": "cash",
            "amount_tendered_paise": 2500,
            "customer": {"phone_number": "+919876543210", "display_name": "Ramesh"},
        }
    )
    assert cash_cust.customer is not None
    assert cash_cust.customer.phone_number == "+919876543210"

    # 3. Method-inapplicable field on Cash rejected
    with pytest.raises(ValidationError):
        CheckoutRequestAdapter.validate_python(
            {"method": "cash", "amount_tendered_paise": 50000, "upi_reference": "ref123"}
        )

    # 4. Valid UPI request
    upi_req = CheckoutRequestAdapter.validate_python(
        {
            "method": "upi",
            "upi_confirmation": "manual",
            "upi_reference": "  UPI-REF-9988  ",
            "customer": None,
        }
    )
    assert upi_req.method == "upi"
    assert upi_req.upi_confirmation == "manual"
    assert upi_req.upi_reference == "UPI-REF-9988"

    # 5. Method-inapplicable field on UPI rejected
    with pytest.raises(ValidationError):
        CheckoutRequestAdapter.validate_python(
            {
                "method": "upi",
                "upi_confirmation": "manual",
                "upi_reference": "UPI123",
                "amount_tendered_paise": 1000,
            }
        )

    # 6. Valid Credit request
    credit_req = CheckoutRequestAdapter.validate_python(
        {
            "method": "credit",
            "customer": {"phone_number": "+919876543210", "display_name": "Ramesh"},
            "credit_due_date": "2026-10-15",
            "note": "  Pay next week  ",
        }
    )
    assert credit_req.method == "credit"
    assert credit_req.credit_due_date == date(2026, 10, 15)
    assert credit_req.note == "Pay next week"

    # 7. Credit without customer rejected
    with pytest.raises(ValidationError):
        CheckoutRequestAdapter.validate_python(
            {
                "method": "credit",
                "credit_due_date": "2026-10-15",
            }
        )

    # 8. Method-inapplicable field on Credit rejected
    with pytest.raises(ValidationError):
        CheckoutRequestAdapter.validate_python(
            {
                "method": "credit",
                "customer": {"phone_number": "+919876543210", "display_name": "Ramesh"},
                "upi_reference": "not_allowed",
            }
        )


def test_bill_response_serialization_with_null_settlement() -> None:
    # Verify draft bill without settlement serializes customer and settlement as null
    now = datetime(2026, 10, 10, 12, 0, 0, tzinfo=UTC)
    draft_bill = Bill(
        id=uuid.uuid4(),
        store_id=uuid.uuid4(),
        number=1,
        status="draft",
        total_paise=1000,
        creator_user_id=uuid.uuid4(),
        version=1,
        created_at=now,
        updated_at=now,
    )
    draft_resp = _to_bill_response(draft_bill)
    assert draft_resp.customer is None
    assert draft_resp.settlement is None

    # Verify historical completed bill without settlement serializes settlement as null
    completed_bill = Bill(
        id=uuid.uuid4(),
        store_id=uuid.uuid4(),
        number=2,
        status="completed",
        total_paise=5000,
        creator_user_id=uuid.uuid4(),
        version=2,
        created_at=now,
        updated_at=now,
        completed_at=now,
    )
    completed_resp = _to_bill_response(completed_bill)
    assert completed_resp.customer is None
    assert completed_resp.settlement is None
