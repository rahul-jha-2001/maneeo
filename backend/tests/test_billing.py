import uuid
from datetime import UTC, datetime
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient

from src.billing.models import Bill
from src.billing.service import _to_bill_response
from src.main import app
from tests.conftest import bootstrap_test_store


def test_bill_response_serialization_does_not_hide_relationship_failures() -> None:
    now = datetime.now(UTC)

    class BrokenBill:
        id = uuid.uuid4()
        store_id = uuid.uuid4()
        number = 1
        status = "draft"
        display_name = None
        total_paise = 0
        version = 1
        creator_user_id = uuid.uuid4()
        created_at = now
        updated_at = now
        completed_at = None
        settlement = None

        @property
        def lines(self) -> list[Any]:
            raise RuntimeError("bill lines were not loaded")

    with pytest.raises(RuntimeError, match="bill lines were not loaded"):
        _to_bill_response(cast(Bill, BrokenBill()))


@pytest.mark.asyncio
async def test_billing_draft_lifecycle_and_snapshots() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Bootstrap store
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="billing-owner",
            phone="+919811223344",
            store_name="Billing Mart",
        )

        # 2. Create catalog product
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Alphonso Mango",
                "barcode": "8901111222333",
                "cost_price_paise": 10000,
                "default_selling_price_paise": 15000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 10000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 15000,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod_data = prod_res.json()
        prod_id = prod_data["id"]
        opt_id = prod_data["selling_options"][0]["id"]

        # 3. Create Draft Bill
        draft_key = str(uuid.uuid4())
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": draft_key},
        )
        assert draft_res.status_code == 201
        bill = draft_res.json()
        bill_id = bill["id"]
        assert bill["number"] == 1
        assert bill["status"] == "draft"
        assert bill["total_paise"] == 0
        assert bill["version"] == 1

        # Idempotent replay of draft creation
        draft_replay = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": draft_key},
        )
        assert draft_replay.status_code == 201
        assert draft_replay.json()["id"] == bill_id

        # 4. Add Line (1500g at 15000 paise per 1000g -> 22500 paise)
        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "selling_option_id": opt_id,
                "base_quantity": 1500,
            },
        )
        assert line_res.status_code == 200
        bill_after_line = line_res.json()
        assert bill_after_line["version"] == 2
        assert bill_after_line["total_paise"] == 22500
        assert len(bill_after_line["lines"]) == 1
        line = bill_after_line["lines"][0]
        line_id = line["id"]
        assert line["product_name"] == "Alphonso Mango"
        assert line["unit_price_paise"] == 15000
        assert line["line_total_paise"] == 22500

        # 5. Modify Product in Catalog to verify line snapshot immutability
        patch_prod = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "Organic Alphonso Mango (Renamed)"},
        )
        assert patch_prod.status_code == 200

        # Fetch bill: Line snapshot must still retain original product name and pricing
        fetched_bill = await client.get(
            f"/api/v1/bills/{bill_id}",
            headers=headers,
        )
        assert fetched_bill.status_code == 200
        snapshot_line = fetched_bill.json()["lines"][0]
        assert snapshot_line["product_name"] == "Alphonso Mango"
        assert snapshot_line["unit_price_paise"] == 15000
        assert snapshot_line["line_total_paise"] == 22500

        # 6. Update Line Quantity (2000g -> 30000 paise)
        update_line_res = await client.patch(
            f"/api/v1/bills/{bill_id}/lines/{line_id}",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"base_quantity": 2000},
        )
        assert update_line_res.status_code == 200
        assert update_line_res.json()["version"] == 3
        assert update_line_res.json()["total_paise"] == 30000
        assert update_line_res.json()["lines"][0]["line_total_paise"] == 30000

        # Stale version check on line update
        stale_res = await client.patch(
            f"/api/v1/bills/{bill_id}/lines/{line_id}",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"base_quantity": 1000},
        )
        assert stale_res.status_code == 409
        assert stale_res.json()["error"]["code"] == "version_conflict"

        # 7. Verify legacy complete returns 404
        legacy_res = await client.post(
            f"/api/v1/bills/{bill_id}/complete",
            headers={**headers, "If-Match": '"3"', "Idempotency-Key": str(uuid.uuid4())},
        )
        assert legacy_res.status_code == 404

        # Checkout the Bill via Cash
        complete_key = str(uuid.uuid4())
        checkout_payload = {"method": "cash", "amount_tendered_paise": 30000}
        complete_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"3"', "Idempotency-Key": complete_key},
            json=checkout_payload,
        )
        assert complete_res.status_code == 200
        completed_bill = complete_res.json()
        assert completed_bill["status"] == "completed"
        assert completed_bill["completed_at"] is not None
        assert completed_bill["total_paise"] == 30000
        assert completed_bill["settlement"] is not None
        assert completed_bill["settlement"]["method"] == "cash"
        assert completed_bill["settlement"]["status"] == "paid"

        # Verify stock deducted: was 10000g, sold 2000g -> now 8000g
        refreshed_prod = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert refreshed_prod.json()["stock_base_quantity"] == 8000

        # Verify ledger has sale entry
        ledger_res = await client.get(f"/api/v1/products/{prod_id}/ledger", headers=headers)
        ledger_entries = ledger_res.json()
        assert any(
            e["type"] == "sale" and e["delta_base_quantity"] == -2000 for e in ledger_entries
        )

        # 8. Checkout Idempotency & Conflict
        # Same idempotency key -> returns 200 with completed bill
        replay_complete = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"3"', "Idempotency-Key": complete_key},
            json=checkout_payload,
        )
        assert replay_complete.status_code == 200
        assert replay_complete.json()["status"] == "completed"

        # Different idempotency key -> returns 409 bill_not_draft
        second_complete = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"4"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 30000},
        )
        assert second_complete.status_code == 409
        assert second_complete.json()["error"]["code"] == "bill_not_draft"

        # 9. Draft Cancellation
        draft2_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        draft2 = draft2_res.json()
        draft2_id = draft2["id"]
        assert draft2["number"] == 2

        cancel_res = await client.post(
            f"/api/v1/bills/{draft2_id}/cancel",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        )
        assert cancel_res.status_code == 200
        assert cancel_res.json()["status"] == "cancelled"

        # Cannot checkout a cancelled bill
        checkout_cancelled = await client.post(
            f"/api/v1/bills/{draft2_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 1000},
        )
        assert checkout_cancelled.status_code == 409
        assert checkout_cancelled.json()["error"]["code"] == "bill_not_draft"
