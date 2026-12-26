import uuid
from datetime import UTC, date, datetime

import pytest
from httpx import ASGITransport, AsyncClient
from pydantic import ValidationError

from src.billing.models import Bill
from src.billing.schemas import (
    CheckoutRequestAdapter,
)
from src.billing.service import _to_bill_response
from src.main import app
from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product, operation, push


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

    # 5a. UPI reference containing only whitespace rejected
    with pytest.raises(ValidationError):
        CheckoutRequestAdapter.validate_python(
            {
                "method": "upi",
                "upi_confirmation": "manual",
                "upi_reference": "   ",
                "customer": None,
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


@pytest.mark.asyncio
async def test_cash_checkout_lifecycle() -> None:
    from httpx import ASGITransport, AsyncClient

    from src.main import app
    from tests.conftest import bootstrap_test_store

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cash-owner",
            phone="+919811002201",
            store_name="Cash Superstore",
        )

        # 1. Create product
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Basmati Rice",
                "barcode": "8901234567890",
                "cost_price_paise": 6000,
                "default_selling_price_paise": 10000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 10000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 10000,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod_data = prod_res.json()
        prod_id = prod_data["id"]
        opt_id = prod_data["selling_options"][0]["id"]

        # 2. Create Draft Bill
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft_res.status_code == 201
        bill = draft_res.json()
        bill_id = bill["id"]
        assert bill["version"] == 1

        # 3. Checkout empty draft -> 400 empty_bill
        empty_chk = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 10000},
        )
        assert empty_chk.status_code == 400
        assert empty_chk.json()["error"]["code"] == "empty_bill"

        # 4. Add Line (2000g -> 20000 paise)
        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 2000},
        )
        assert line_res.status_code == 200
        bill_v2 = line_res.json()
        assert bill_v2["version"] == 2
        assert bill_v2["total_paise"] == 20000

        # 5. Tender too low -> 400 cash_received_too_low
        low_chk = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 15000},
        )
        assert low_chk.status_code == 400
        assert low_chk.json()["error"]["code"] == "cash_received_too_low"

        # 6. Stale If-Match -> 409 version_conflict
        stale_chk = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 25000},
        )
        assert stale_chk.status_code == 409
        assert stale_chk.json()["error"]["code"] == "version_conflict"
        assert stale_chk.json()["error"]["details"]["current_version"] == 2

        # 7. Valid Cash checkout with customer and change
        chk_key = str(uuid.uuid4())
        checkout_payload = {
            "method": "cash",
            "amount_tendered_paise": 25000,
            "customer": {
                "phone_number": "+919876543210",
                "display_name": "Anita Sharma",
            },
        }
        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": chk_key},
            json=checkout_payload,
        )
        assert chk_res.status_code == 200
        assert chk_res.headers["ETag"] == '"3"'
        chk_data = chk_res.json()
        assert chk_data["status"] == "completed"
        assert chk_data["version"] == 3
        assert chk_data["total_paise"] == 20000
        assert chk_data["completed_at"] is not None

        # Verify settlement in response
        settlement = chk_data["settlement"]
        assert settlement is not None
        assert settlement["method"] == "cash"
        assert settlement["status"] == "paid"
        assert settlement["amount_due_paise"] == 20000
        assert settlement["amount_tendered_paise"] == 25000
        assert settlement["change_due_paise"] == 5000
        assert settlement["upi_confirmation"] is None
        assert settlement["credit_due_date"] is None

        # Verify customer in response
        customer = chk_data["customer"]
        assert customer is not None
        assert customer["phone_number"] == "+919876543210"
        assert customer["display_name"] == "Anita Sharma"

        # 8. Stock deduction & ledger
        prod_after = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert prod_after.json()["stock_base_quantity"] == 8000

        ledger_res = await client.get(f"/api/v1/products/{prod_id}/ledger", headers=headers)
        entries = ledger_res.json()
        assert any(
            e["type"] == "sale" and e["delta_base_quantity"] == -2000 and e["bill_id"] == bill_id
            for e in entries
        )

        # 9. Idempotent replay of checkout
        replay_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": chk_key},
            json=checkout_payload,
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["id"] == bill_id
        assert replay_res.json()["version"] == 3

        # 10. Idempotency conflict with modified payload
        conflict_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": chk_key},
            json={"method": "cash", "amount_tendered_paise": 30000},
        )
        assert conflict_res.status_code == 409
        assert conflict_res.json()["error"]["code"] == "idempotency_conflict"

        # 11. Checkout already completed bill with new key -> 409 bill_not_draft
        second_chk = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"3"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 20000},
        )
        assert second_chk.status_code == 409
        assert second_chk.json()["error"]["code"] == "bill_not_draft"


@pytest.mark.asyncio
async def test_upi_checkout_lifecycle() -> None:
    from httpx import ASGITransport, AsyncClient

    from src.main import app
    from tests.conftest import bootstrap_test_store

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="upi-owner",
            phone="+919811002202",
            store_name="UPI Superstore",
        )

        # Create product & draft
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Tea Powder",
                "barcode": "8902233445566",
                "cost_price_paise": 4000,
                "default_selling_price_paise": 5000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 50,
                "selling_options": [
                    {
                        "label": "Pack",
                        "base_units_per_input_unit": 1,
                        "price_paise": 5000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        opt_id = prod_res.json()["selling_options"][0]["id"]

        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = draft_res.json()["id"]

        # Add line (1 piece -> 5000 paise)
        await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

        # 1. UPI checkout before profile configured -> 400 upi_not_configured
        upi_fail = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "method": "upi",
                "upi_confirmation": "manual",
                "upi_reference": "TXN12345",
            },
        )
        assert upi_fail.status_code == 400
        assert upi_fail.json()["error"]["code"] == "upi_not_configured"

        # 2. Configure payment profile
        prof_res = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers, "If-Match": '"0"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "store@upi", "upi_payee_name": "UPI Mart"},
        )
        assert prof_res.status_code == 200

        # 3. UPI checkout with blank/whitespace reference rejected -> 422
        upi_blank = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "method": "upi",
                "upi_confirmation": "manual",
                "upi_reference": "    ",
            },
        )
        assert upi_blank.status_code == 422

        # 4. Successful UPI checkout
        upi_ok = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "method": "upi",
                "upi_confirmation": "manual",
                "upi_reference": "  UPI-REF-8899  ",
            },
        )
        assert upi_ok.status_code == 200
        upi_data = upi_ok.json()
        assert upi_data["status"] == "completed"
        assert upi_data["settlement"]["method"] == "upi"
        assert upi_data["settlement"]["status"] == "paid"
        assert upi_data["settlement"]["upi_confirmation"] == "manual"
        assert upi_data["settlement"]["upi_reference"] == "UPI-REF-8899"
        assert upi_data["settlement"]["amount_tendered_paise"] == 5000
        assert upi_data["settlement"]["change_due_paise"] == 0


@pytest.mark.asyncio
async def test_credit_checkout_lifecycle() -> None:
    from httpx import ASGITransport, AsyncClient

    from src.main import app
    from tests.conftest import bootstrap_test_store

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="credit-owner",
            phone="+919811002203",
            store_name="Credit Superstore",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Coffee Pack",
                "barcode": "8903344556677",
                "cost_price_paise": 8000,
                "default_selling_price_paise": 12000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 20,
                "selling_options": [
                    {
                        "label": "Pack",
                        "base_units_per_input_unit": 1,
                        "price_paise": 12000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        opt_id = prod_res.json()["selling_options"][0]["id"]

        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = draft_res.json()["id"]

        await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

        # 1. Past due date -> 422 invalid_credit_due_date
        past_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "method": "credit",
                "customer": {"phone_number": "+919876543211", "display_name": "Rohan"},
                "credit_due_date": "2020-01-01",
            },
        )
        assert past_res.status_code == 422
        assert past_res.json()["error"]["code"] == "invalid_credit_due_date"

        # 2. Valid credit checkout
        credit_ok = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "method": "credit",
                "customer": {"phone_number": "+919876543211", "display_name": "Rohan"},
                "credit_due_date": "2029-12-31",
                "note": "  Pay by year end  ",
            },
        )
        assert credit_ok.status_code == 200
        credit_data = credit_ok.json()
        assert credit_data["status"] == "completed"
        assert credit_data["settlement"]["method"] == "credit"
        assert credit_data["settlement"]["status"] == "outstanding"
        assert credit_data["settlement"]["amount_tendered_paise"] == 0
        assert credit_data["settlement"]["change_due_paise"] == 0
        assert credit_data["settlement"]["credit_due_date"] == "2029-12-31"
        assert credit_data["settlement"]["note"] == "Pay by year end"
        assert credit_data["customer"]["display_name"] == "Rohan"
        assert credit_data["customer"]["phone_number"] == "+919876543211"


@pytest.mark.asyncio
async def test_checkout_validation_errors_do_not_echo_sensitive_request_values() -> None:
    from httpx import ASGITransport, AsyncClient

    from src.main import app
    from tests.conftest import bootstrap_test_store

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="validation-redaction-owner",
            phone="+919811002204",
            store_name="Validation Redaction Store",
        )
        private_phone = "+919999888877"
        private_reference = "PRIVATE-UPI-REFERENCE"

        response = await client.post(
            f"/api/v1/bills/{uuid.uuid4()}/checkout",
            headers={
                **headers,
                "If-Match": '"1"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "method": "unsupported",
                "upi_reference": private_reference,
                "customer": {
                    "phone_number": private_phone,
                    "display_name": "Private Customer",
                },
            },
        )

        assert response.status_code == 422
        assert response.json()["error"]["code"] == "validation_error"
        assert private_phone not in response.text
        assert private_reference not in response.text


@pytest.mark.asyncio
async def test_checkout_allows_line_on_option_deactivated_after_add() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="deactivated-checkout-owner",
            phone="+919811002205",
            store_name="Deactivated Option Checkout Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Wheat Grain",
                "base_unit": "gram",
                "cost_price_paise": 2000,
                "default_selling_price_paise": 3000,
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 3000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                        "kind": "measured",
                    },
                    {
                        "label": "25 kg sack",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 70000,
                        "priced_base_quantity": 25000,
                        "sort_order": 1,
                        "kind": "fixed",
                    },
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        opt1 = prod["selling_options"][0]
        opt2 = prod["selling_options"][1]

        # 1. Create draft bill and add Option 2 (sack)
        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill = bill_res.json()
        bill_id = bill["id"]

        add_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt2["id"], "base_quantity": 25000},
        )
        assert add_res.status_code == 200
        bill_version = add_res.json()["version"]

        # 2. Deactivate Option 2 via product PATCH (keep only Option 1)
        patch_res = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": [opt1, {**opt2, "is_active": False}]},
        )
        assert patch_res.status_code == 200
        turned_off = next(o for o in patch_res.json()["selling_options"] if o["id"] == opt2["id"])
        assert turned_off["is_active"] is False

        # 3. Checkout allows the already-added line even though option was deactivated
        checkout_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={
                **headers,
                "If-Match": f'"{bill_version}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"method": "cash", "amount_tendered_paise": 70000},
        )
        assert checkout_res.status_code == 200
        assert checkout_res.json()["status"] == "completed"

        # 4. Verify product stock fell by 25000 (from 50000 to 25000)
        prod_after = await client.get(f"/api/v1/products/{prod['id']}", headers=headers)
        assert prod_after.status_code == 200
        assert prod_after.json()["stock_base_quantity"] == 25000


@pytest.mark.asyncio
async def test_checkout_snapshots_known_product_cost_on_every_bill_line() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cost-snap-owner-1",
            phone="+919811223381",
            store_name="Cost Snap Store 1",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Known Cost Rice",
                "cost_price_paise": 100000,
                "cost_basis_base_quantity": 25000,
                "default_selling_price_paise": 150000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "5 kg",
                        "base_units_per_input_unit": 5000,
                        "price_paise": 35000,
                        "priced_base_quantity": 5000,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 5000},
        )
        assert line_res.status_code == 200

        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 35000},
        )
        assert chk_res.status_code == 200

        cost_res = await client.get(f"/api/v1/bills/{bill_id}/cost", headers=headers)
        assert cost_res.status_code == 200
        cost_data = cost_res.json()
        assert cost_data["bill_id"] == bill_id
        assert cost_data["total_revenue_paise"] == 35000
        assert cost_data["total_cost_paise"] == 20000
        assert cost_data["gross_profit_paise"] == 15000
        assert len(cost_data["lines"]) == 1
        line_cost = cost_data["lines"][0]
        assert line_cost["cost_price_paise"] == 100000
        assert line_cost["cost_basis_base_quantity"] == 25000
        assert line_cost["line_cost_total_paise"] == 20000


@pytest.mark.asyncio
async def test_checkout_keeps_cost_null_when_product_cost_basis_is_unknown() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cost-null-owner",
            phone="+919811223382",
            store_name="Cost Null Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Unknown Cost Rice",
                "default_selling_price_paise": 10000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 10000,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1000},
        )

        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 10000},
        )
        assert chk_res.status_code == 200

        cost_res = await client.get(f"/api/v1/bills/{bill_id}/cost", headers=headers)
        assert cost_res.status_code == 200
        cost_data = cost_res.json()
        assert cost_data["total_revenue_paise"] == 10000
        assert cost_data["total_cost_paise"] is None
        assert cost_data["gross_profit_paise"] is None
        assert len(cost_data["lines"]) == 1
        line_cost = cost_data["lines"][0]
        assert line_cost["cost_price_paise"] is None
        assert line_cost["cost_basis_base_quantity"] is None
        assert line_cost["line_cost_total_paise"] is None


@pytest.mark.asyncio
async def test_product_cost_change_after_checkout_does_not_rewrite_bill_cost() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cost-immutable-owner",
            phone="+919811223383",
            store_name="Cost Immutable Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Cost Test Item",
                "cost_price_paise": 100000,
                "cost_basis_base_quantity": 25000,
                "default_selling_price_paise": 150000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "5 kg",
                        "base_units_per_input_unit": 5000,
                        "price_paise": 35000,
                        "priced_base_quantity": 5000,
                    }
                ],
            },
        )
        prod_id = prod_res.json()["id"]
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 5000},
        )

        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 35000},
        )
        assert chk_res.status_code == 200

        # Change live product cost
        current_prod = (await client.get(f"/api/v1/products/{prod_id}", headers=headers)).json()
        patch_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={
                **headers,
                "If-Match": f'"{current_prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"cost_price_paise": 200000},
        )
        assert patch_res.status_code == 200

        # Verify historical bill cost remains 20000
        cost_res = await client.get(f"/api/v1/bills/{bill_id}/cost", headers=headers)
        assert cost_res.status_code == 200
        cost_data = cost_res.json()
        assert cost_data["total_cost_paise"] == 20000
        assert cost_data["lines"][0]["line_cost_total_paise"] == 20000


@pytest.mark.asyncio
async def test_bill_cost_endpoint_requires_store_manage() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="cost-perm-owner",
            phone="+919811223384",
            store_name="Cost Perm Store",
        )
        # Register a cashier user without store.manage
        cashier_token = "fake-token:cost-cashier-uid:+919811223385"
        cashier_auth = {"Authorization": f"Bearer {cashier_token}"}
        await client.post(
            "/api/v1/auth/bootstrap",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Cashier User"},
        )
        jc_res = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = jc_res.json()["join_code"]

        req_res = await client.post(
            "/api/v1/store-access-requests",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={"join_code": join_code},
        )
        req_id = req_res.json()["id"]

        await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"role_codes": ["cashier"]},
        )
        cashier_headers = {**cashier_auth, "X-Store-ID": store_id}

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**owner_headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        # Cashier calling GET /cost -> 403 Forbidden
        cost_res = await client.get(f"/api/v1/bills/{bill_id}/cost", headers=cashier_headers)
        assert cost_res.status_code == 403


@pytest.mark.asyncio
async def test_standard_bill_response_never_contains_cost_fields() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cost-leak-owner",
            phone="+919811223386",
            store_name="Cost Leak Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Leak Check Item",
                "cost_price_paise": 100000,
                "cost_basis_base_quantity": 25000,
                "default_selling_price_paise": 150000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "5 kg",
                        "base_units_per_input_unit": 5000,
                        "price_paise": 35000,
                        "priced_base_quantity": 5000,
                    }
                ],
            },
        )
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 5000},
        )
        await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 35000},
        )

        std_bill = (await client.get(f"/api/v1/bills/{bill_id}", headers=headers)).json()
        forbidden_keys = {
            "cost_price_paise",
            "cost_basis_base_quantity",
            "line_cost_total_paise",
            "total_cost_paise",
            "gross_profit_paise",
        }
        assert not (forbidden_keys & set(std_bill.keys()))
        for line in std_bill.get("lines", []):
            assert not (forbidden_keys & set(line.keys()))


async def _assert_rejected_checkout_is_inert(
    client: AsyncClient,
    headers: dict[str, str],
    bill_id: str,
    product_id: str,
    opening_stock: int,
) -> None:
    """A guard rejection must not touch the bill, stock, ledger, or settlement."""
    bill = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
    assert bill.status_code == 200
    assert bill.json()["status"] == "draft"
    assert bill.json()["version"] == 2
    assert bill.json()["settlement"] is None

    product = await client.get(f"/api/v1/products/{product_id}", headers=headers)
    assert product.json()["stock_base_quantity"] == opening_stock

    ledger = await client.get(f"/api/v1/products/{product_id}/ledger", headers=headers)
    assert not any(
        entry["type"] == "sale" and entry["bill_id"] == bill_id for entry in ledger.json()
    )


@pytest.mark.asyncio
async def test_checkout_allows_the_creator_from_another_device() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="guard-device-owner",
            phone="+919700200001",
            store_name="Guard Device Store",
        )
        product_id, option_id = await create_product(client, headers, opening_stock=100000)
        device_a = uuid.uuid4()
        device_b = uuid.uuid4()

        owned = await client.post(
            "/api/v1/bills",
            headers={
                **headers,
                "Idempotency-Key": str(uuid.uuid4()),
                "X-Device-ID": str(device_a),
            },
        )
        assert owned.status_code == 201
        owned_id = owned.json()["id"]
        line = await client.post(
            f"/api/v1/bills/{owned_id}/lines",
            headers={
                **headers,
                "If-Match": '"1"',
                "Idempotency-Key": str(uuid.uuid4()),
                "X-Device-ID": str(device_a),
            },
            json={"selling_option_id": str(option_id), "base_quantity": 1000},
        )
        assert line.status_code == 200
        assert line.json()["version"] == 2

        payload = {"method": "cash", "amount_tendered_paise": 15000}

        # Device identity is sync metadata, not authorization. The user who
        # created the draft can check it out from another installation.
        other_device = await client.post(
            f"/api/v1/bills/{owned_id}/checkout",
            headers={
                **headers,
                "If-Match": '"2"',
                "Idempotency-Key": str(uuid.uuid4()),
                "X-Device-ID": str(device_b),
            },
            json=payload,
        )
        assert other_device.status_code == 200, other_device.text
        assert other_device.json()["status"] == "completed"

        # An untouched legacy draft with no device headers stays compatible.
        legacy = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert legacy.status_code == 201
        legacy_id = legacy.json()["id"]
        legacy_line = await client.post(
            f"/api/v1/bills/{legacy_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": str(option_id), "base_quantity": 1000},
        )
        assert legacy_line.status_code == 200
        legacy_checkout = await client.post(
            f"/api/v1/bills/{legacy_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 15000},
        )
        assert legacy_checkout.status_code == 200, legacy_checkout.text

        stock = await client.get(f"/api/v1/products/{product_id}", headers=headers)
        assert stock.json()["stock_base_quantity"] == 98000


@pytest.mark.asyncio
async def test_checkout_guard_requires_exact_synchronized_sequence() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="guard-sequence-owner",
            phone="+919700200002",
            store_name="Guard Sequence Store",
        )
        product_id, option_id = await create_product(client, headers, opening_stock=100000)

        device = uuid.uuid4()
        bill_id = uuid.uuid4()
        line_id = uuid.uuid4()

        sync = await push(
            client,
            headers,
            device,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device,
                    device_sequence=1,
                    payload={"display_name": "Sequence order"},
                ),
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device,
                    device_sequence=2,
                    base_version=1,
                    payload={
                        "line_id": str(line_id),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                ),
            ],
        )
        assert sync.status_code == 200, sync.text
        assert [r["status"] for r in sync.json()["results"]] == ["applied", "applied"]

        payload = {"method": "cash", "amount_tendered_paise": 15000}

        for sequence_header in ({"X-Draft-Sequence": "1"}, {"X-Draft-Sequence": "3"}, {}):
            rejected = await client.post(
                f"/api/v1/bills/{bill_id}/checkout",
                headers={
                    **headers,
                    "If-Match": '"2"',
                    "Idempotency-Key": str(uuid.uuid4()),
                    "X-Device-ID": str(device),
                    **sequence_header,
                },
                json=payload,
            )
            assert rejected.status_code == 409, rejected.text
            assert rejected.json()["error"]["code"] == "draft_not_synchronized"

        await _assert_rejected_checkout_is_inert(
            client, headers, str(bill_id), str(product_id), opening_stock=100000
        )

        exact = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={
                **headers,
                "If-Match": '"2"',
                "Idempotency-Key": str(uuid.uuid4()),
                "X-Device-ID": str(device),
                "X-Draft-Sequence": "2",
            },
            json=payload,
        )
        assert exact.status_code == 200, exact.text
        assert exact.json()["status"] == "completed"
        assert exact.json()["version"] == 3

        stock = await client.get(f"/api/v1/products/{product_id}", headers=headers)
        assert stock.json()["stock_base_quantity"] == 99000


@pytest.mark.asyncio
@pytest.mark.parametrize("policy", ["allow", "warn"])
async def test_checkout_allows_negative_stock_under_allow_and_warn(policy: str) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid=f"neg-checkout-{policy}",
            phone=f"+91970030000{1 if policy == 'allow' else 2}",
            store_name=f"Policy {policy} Store",
        )
        policy_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": policy},
        )
        assert policy_res.status_code == 200, policy_res.text

        product_id, option_id = await create_product(
            client,
            headers,
            base_unit="piece",
            units_per_input=1,
            price_paise=1000,
            kind="fixed",
            opening_stock=0,
        )

        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft_res.status_code == 201, draft_res.text
        bill_id = draft_res.json()["id"]

        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": str(option_id), "base_quantity": 1},
        )
        assert line_res.status_code == 200, line_res.text

        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 1000},
        )
        assert chk_res.status_code == 200, chk_res.text
        assert chk_res.json()["status"] == "completed"

        prod_after = await client.get(f"/api/v1/products/{product_id}", headers=headers)
        assert prod_after.status_code == 200
        assert prod_after.json()["stock_base_quantity"] == -1

        ledger_res = await client.get(f"/api/v1/products/{product_id}/ledger", headers=headers)
        assert ledger_res.status_code == 200
        assert any(
            e["type"] == "sale" and e["delta_base_quantity"] == -1 and e["bill_id"] == bill_id
            for e in ledger_res.json()
        )


@pytest.mark.asyncio
async def test_checkout_blocks_negative_stock_under_block_policy() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="neg-checkout-block",
            phone="+919700300003",
            store_name="Policy block Store",
        )
        policy_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "block"},
        )
        assert policy_res.status_code == 200, policy_res.text

        product_id, option_id = await create_product(
            client,
            headers,
            base_unit="piece",
            units_per_input=1,
            price_paise=1000,
            kind="fixed",
            opening_stock=0,
        )

        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft_res.status_code == 201, draft_res.text
        bill_id = draft_res.json()["id"]

        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": str(option_id), "base_quantity": 1},
        )
        assert line_res.status_code == 200, line_res.text

        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 1000},
        )
        assert chk_res.status_code == 409, chk_res.text
        assert chk_res.json()["error"]["code"] == "insufficient_stock"

        await _assert_rejected_checkout_is_inert(
            client, headers, bill_id, str(product_id), opening_stock=0
        )
