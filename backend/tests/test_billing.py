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


@pytest.mark.asyncio
async def test_fixed_pack_rejects_fractional_quantity_on_add() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-1",
            phone="+919811223301",
            store_name="Pack Store 1",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Basmati Rice Sack",
                "base_unit": "gram",
                "cost_price_paise": 100000,
                "default_selling_price_paise": 135000,
                "opening_stock_base_quantity": 100000,
                "selling_options": [
                    {
                        "label": "25 kg sack",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 135000,
                        "priced_base_quantity": 25000,
                        "sort_order": 0,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        opt_id = prod["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        # 12500 is fractional pack (0.5 packs)
        res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "selling_option_id": opt_id,
                "base_quantity": 12500,
            },
        )
        assert res.status_code == 422
        err = res.json()["error"]
        assert err["code"] == "invalid_fixed_quantity"
        assert err["details"]["pack_base_quantity"] == 25000


@pytest.mark.asyncio
async def test_fixed_pack_rejects_fractional_quantity_on_patch() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-2",
            phone="+919811223302",
            store_name="Pack Store 2",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Basmati Rice Sack",
                "base_unit": "gram",
                "cost_price_paise": 100000,
                "default_selling_price_paise": 135000,
                "opening_stock_base_quantity": 100000,
                "selling_options": [
                    {
                        "label": "25 kg sack",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 135000,
                        "priced_base_quantity": 25000,
                        "sort_order": 0,
                        "kind": "fixed",
                    }
                ],
            },
        )
        prod = prod_res.json()
        opt_id = prod["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        add_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "selling_option_id": opt_id,
                "base_quantity": 25000,
            },
        )
        assert add_res.status_code == 200
        line_id = add_res.json()["lines"][0]["id"]

        # PATCH to non-multiple 30000
        patch_res = await client.patch(
            f"/api/v1/bills/{bill_id}/lines/{line_id}",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"base_quantity": 30000},
        )
        assert patch_res.status_code == 422
        assert patch_res.json()["error"]["code"] == "invalid_fixed_quantity"


@pytest.mark.asyncio
async def test_two_fixed_packs_priced_at_twice_pack_price() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-3",
            phone="+919811223303",
            store_name="Pack Store 3",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Basmati Rice Sack",
                "base_unit": "gram",
                "cost_price_paise": 100000,
                "default_selling_price_paise": 135000,
                "opening_stock_base_quantity": 100000,
                "selling_options": [
                    {
                        "label": "25 kg sack",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 135000,
                        "priced_base_quantity": 25000,
                        "sort_order": 0,
                        "kind": "fixed",
                    }
                ],
            },
        )
        prod = prod_res.json()
        opt_id = prod["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        add_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "selling_option_id": opt_id,
                "base_quantity": 50000,
            },
        )
        assert add_res.status_code == 200
        bill_data = add_res.json()
        assert bill_data["lines"][0]["line_total_paise"] == 270000
        assert bill_data["total_paise"] == 270000


@pytest.mark.asyncio
async def test_measured_line_prices_exactly() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="measured-owner-1",
            phone="+919811223304",
            store_name="Measured Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Loose Sugar",
                "base_unit": "gram",
                "cost_price_paise": 4000,
                "default_selling_price_paise": 6000,
                "opening_stock_base_quantity": 100000,
                "selling_options": [
                    {
                        "label": "per kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 6000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                        "kind": "measured",
                    }
                ],
            },
        )
        prod = prod_res.json()
        opt_id = prod["selling_options"][0]["id"]

        # Bill 1: 2500 g -> 15000 paise
        bill1_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill1_id = bill1_res.json()["id"]
        add1 = await client.post(
            f"/api/v1/bills/{bill1_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 2500},
        )
        assert add1.status_code == 200
        assert add1.json()["lines"][0]["line_total_paise"] == 15000

        # Bill 2: 2355 g -> 14130 paise
        bill2_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill2_id = bill2_res.json()["id"]
        add2 = await client.post(
            f"/api/v1/bills/{bill2_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 2355},
        )
        assert add2.status_code == 200
        assert add2.json()["lines"][0]["line_total_paise"] == 14130


@pytest.mark.asyncio
async def test_add_line_rejects_inactive_option() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inactive-opt-owner",
            phone="+919811223305",
            store_name="Inactive Opt Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Tea",
                "base_unit": "gram",
                "cost_price_paise": 2000,
                "default_selling_price_paise": 3000,
                "opening_stock_base_quantity": 10000,
                "selling_options": [
                    {
                        "label": "Loose 100g",
                        "base_units_per_input_unit": 100,
                        "price_paise": 3000,
                        "priced_base_quantity": 100,
                        "sort_order": 0,
                    },
                    {
                        "label": "Loose 500g",
                        "base_units_per_input_unit": 500,
                        "price_paise": 14000,
                        "priced_base_quantity": 500,
                        "sort_order": 1,
                    },
                ],
            },
        )
        prod = prod_res.json()
        prod_id = prod["id"]
        opt2_id = prod["selling_options"][1]["id"]

        # Bill opt2 on a draft bill so it has bill references
        b1_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b1_id = b1_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt2_id, "base_quantity": 500},
        )

        # Turn opt2 off explicitly; it stays in the list
        patch_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "selling_options": [
                    {
                        "id": prod["selling_options"][0]["id"],
                        "label": "Loose 100g",
                        "base_units_per_input_unit": 100,
                        "price_paise": 3000,
                        "priced_base_quantity": 100,
                        "sort_order": 0,
                        "is_active": True,
                    },
                    {
                        "id": opt2_id,
                        "label": "Loose 500g",
                        "base_units_per_input_unit": 500,
                        "price_paise": 14000,
                        "priced_base_quantity": 500,
                        "sort_order": 1,
                        "is_active": False,
                    },
                ]
            },
        )
        assert patch_res.status_code == 200
        patch_data = patch_res.json()
        assert len(patch_data["selling_options"]) == 2
        turned_off = next(o for o in patch_data["selling_options"] if o["id"] == opt2_id)
        assert turned_off["is_active"] is False

        # New draft bill attempting to add opt2
        b2_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b2_id = b2_res.json()["id"]
        add_inactive = await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt2_id, "base_quantity": 500},
        )
        assert add_inactive.status_code == 409
        assert add_inactive.json()["error"]["code"] == "selling_option_inactive"


@pytest.mark.asyncio
async def test_bill_line_response_includes_option_kind_and_base_unit() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="snapshot-owner-1",
            phone="+919811223306",
            store_name="Snapshot Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Sunflower Oil",
                "base_unit": "millilitre",
                "cost_price_paise": 12000,
                "default_selling_price_paise": 15000,
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "1 L Pouch",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 15000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                        "kind": "fixed",
                    }
                ],
            },
        )
        prod = prod_res.json()
        opt_id = prod["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        add_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1000},
        )
        assert add_res.status_code == 200
        line = add_res.json()["lines"][0]
        assert line["selling_option_kind"] == "fixed"
        assert line["product_base_unit"] == "millilitre"


async def _replace_fixture(
    client: AsyncClient, uid: str, phone: str
) -> tuple[dict[str, str], dict[str, Any], str]:
    """Store with a rice product (loose per-kg + 25 kg sack) and one empty draft bill."""
    _, _, headers = await bootstrap_test_store(
        client=client, uid=uid, phone=phone, store_name=f"Replace {uid}"
    )
    prod_res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": "Basmati Rice",
            "base_unit": "gram",
            "cost_price_paise": 100000,
            "default_selling_price_paise": 6000,
            "opening_stock_base_quantity": 200000,
            "selling_options": [
                {
                    "label": "per kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 6000,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                    "kind": "measured",
                },
                {
                    "label": "25 kg sack",
                    "base_units_per_input_unit": 25000,
                    "price_paise": 135000,
                    "priced_base_quantity": 25000,
                    "sort_order": 1,
                    "kind": "fixed",
                },
            ],
        },
    )
    assert prod_res.status_code == 201, prod_res.text
    bill_res = await client.post(
        "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
    )
    return headers, prod_res.json(), bill_res.json()["id"]


async def _add_line(
    client: AsyncClient,
    headers: dict[str, str],
    bill_id: str,
    version: int,
    option_id: str,
    base_quantity: int,
) -> dict[str, Any]:
    res = await client.post(
        f"/api/v1/bills/{bill_id}/lines",
        headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
        json={"selling_option_id": option_id, "base_quantity": base_quantity},
    )
    assert res.status_code == 200, res.text
    return cast(dict[str, Any], res.json())


def _patch_line(
    client: AsyncClient,
    headers: dict[str, str],
    bill_id: str,
    line_id: str,
    version: int,
    body: dict[str, Any],
    key: uuid.UUID | None = None,
) -> Any:
    return client.patch(
        f"/api/v1/bills/{bill_id}/lines/{line_id}",
        headers={
            **headers,
            "If-Match": f'"{version}"',
            "Idempotency-Key": str(key or uuid.uuid4()),
        },
        json=body,
    )


@pytest.mark.asyncio
async def test_patch_line_replaces_option_loose_to_sack() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-1", "+919811223310")
        loose_id, sack_id = (o["id"] for o in prod["selling_options"])
        bill = await _add_line(client, headers, bill_id, 1, loose_id, 25000)
        line_id = bill["lines"][0]["id"]

        res = await _patch_line(
            client,
            headers,
            bill_id,
            line_id,
            2,
            {"base_quantity": 25000, "selling_option_id": sack_id},
        )

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["version"] == 3
        assert body["total_paise"] == 135000
        assert len(body["lines"]) == 1
        line = body["lines"][0]
        assert line["selling_option_id"] == sack_id
        assert line["selling_option_label"] == "25 kg sack"
        assert line["selling_option_kind"] == "fixed"
        assert line["base_units_per_input_unit"] == 25000
        assert line["unit_price_paise"] == 135000
        assert line["priced_base_quantity"] == 25000
        assert line["base_quantity"] == 25000
        assert line["line_total_paise"] == 135000
        assert line["product_name"] == "Basmati Rice"
        assert line["product_base_unit"] == "gram"


@pytest.mark.asyncio
async def test_patch_line_replacement_merges_into_existing_target_line() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-2", "+919811223311")
        loose_id, sack_id = (o["id"] for o in prod["selling_options"])
        await _add_line(client, headers, bill_id, 1, sack_id, 25000)
        bill = await _add_line(client, headers, bill_id, 2, loose_id, 5000)
        loose_line = next(ln for ln in bill["lines"] if ln["selling_option_id"] == loose_id)

        res = await _patch_line(
            client,
            headers,
            bill_id,
            loose_line["id"],
            3,
            {"base_quantity": 25000, "selling_option_id": sack_id},
        )

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["version"] == 4
        assert len(body["lines"]) == 1
        assert body["lines"][0]["selling_option_id"] == sack_id
        assert body["lines"][0]["base_quantity"] == 50000
        assert body["lines"][0]["line_total_paise"] == 270000
        assert body["total_paise"] == 270000


@pytest.mark.asyncio
async def test_patch_line_without_option_keeps_quantity_only_behaviour() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-3", "+919811223312")
        loose_id = prod["selling_options"][0]["id"]
        bill = await _add_line(client, headers, bill_id, 1, loose_id, 25000)
        line_id = bill["lines"][0]["id"]

        res = await _patch_line(client, headers, bill_id, line_id, 2, {"base_quantity": 2000})

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["lines"][0]["id"] == line_id
        assert body["lines"][0]["selling_option_id"] == loose_id
        assert body["lines"][0]["base_quantity"] == 2000
        assert body["total_paise"] == 12000


@pytest.mark.asyncio
async def test_patch_line_rejects_option_from_another_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-4", "+919811223313")
        loose_id = prod["selling_options"][0]["id"]
        other = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Salt",
                "base_unit": "piece",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 2000,
                "opening_stock_base_quantity": 50,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 2000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        other_opt = other.json()["selling_options"][0]["id"]
        bill = await _add_line(client, headers, bill_id, 1, loose_id, 3000)
        line_id = bill["lines"][0]["id"]

        res = await _patch_line(
            client,
            headers,
            bill_id,
            line_id,
            2,
            {"base_quantity": 1, "selling_option_id": other_opt},
        )

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_selling_option"
        current = (await client.get(f"/api/v1/bills/{bill_id}", headers=headers)).json()
        assert current["version"] == 2
        assert current["lines"][0]["selling_option_id"] == loose_id
        assert current["lines"][0]["base_quantity"] == 3000


@pytest.mark.asyncio
async def test_patch_line_rejects_retired_target_option() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-5", "+919811223314")
        loose, sack = prod["selling_options"]
        bill = await _add_line(client, headers, bill_id, 1, loose["id"], 3000)
        line_id = bill["lines"][0]["id"]
        retire = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={
                "selling_options": [
                    {
                        "id": loose["id"],
                        "label": "per kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 6000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                        "kind": "measured",
                        "is_active": True,
                    },
                    {
                        "id": sack["id"],
                        "label": "25 kg sack",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 135000,
                        "priced_base_quantity": 25000,
                        "sort_order": 1,
                        "kind": "fixed",
                        "is_active": False,
                    },
                ]
            },
        )
        assert retire.status_code == 200, retire.text

        res = await _patch_line(
            client,
            headers,
            bill_id,
            line_id,
            2,
            {"base_quantity": 25000, "selling_option_id": sack["id"]},
        )

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "selling_option_inactive"
        current = (await client.get(f"/api/v1/bills/{bill_id}", headers=headers)).json()
        assert current["version"] == 2
        assert current["lines"][0]["selling_option_id"] == loose["id"]


@pytest.mark.asyncio
async def test_patch_line_replacement_validates_target_pack_multiple() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-6", "+919811223315")
        loose_id, sack_id = (o["id"] for o in prod["selling_options"])
        bill = await _add_line(client, headers, bill_id, 1, loose_id, 30000)
        line_id = bill["lines"][0]["id"]

        res = await _patch_line(
            client,
            headers,
            bill_id,
            line_id,
            2,
            {"base_quantity": 30000, "selling_option_id": sack_id},
        )

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_fixed_quantity"
        current = (await client.get(f"/api/v1/bills/{bill_id}", headers=headers)).json()
        assert current["version"] == 2
        assert current["total_paise"] == 180000
        assert current["lines"][0]["selling_option_id"] == loose_id


@pytest.mark.asyncio
async def test_patch_line_zero_quantity_with_option_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-7", "+919811223316")
        loose_id, sack_id = (o["id"] for o in prod["selling_options"])
        bill = await _add_line(client, headers, bill_id, 1, loose_id, 3000)
        line_id = bill["lines"][0]["id"]

        res = await _patch_line(
            client,
            headers,
            bill_id,
            line_id,
            2,
            {"base_quantity": 0, "selling_option_id": sack_id},
        )

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_bill_line_update"
        current = (await client.get(f"/api/v1/bills/{bill_id}", headers=headers)).json()
        assert len(current["lines"]) == 1
        assert current["version"] == 2


@pytest.mark.asyncio
async def test_patch_line_replacement_with_stale_version_conflicts() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers, prod, bill_id = await _replace_fixture(client, "repl-owner-8", "+919811223317")
        loose_id, sack_id = (o["id"] for o in prod["selling_options"])
        bill = await _add_line(client, headers, bill_id, 1, loose_id, 25000)
        line_id = bill["lines"][0]["id"]

        res = await _patch_line(
            client,
            headers,
            bill_id,
            line_id,
            1,
            {"base_quantity": 25000, "selling_option_id": sack_id},
        )

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "version_conflict"
        current = (await client.get(f"/api/v1/bills/{bill_id}", headers=headers)).json()
        assert current["lines"][0]["selling_option_id"] == loose_id


@pytest.mark.asyncio
async def test_completed_bill_snapshot_survives_live_product_edits() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="snap-owner-1",
            phone="+919811223399",
            store_name="Snapshot Mart",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Original rice",
                "barcode": "8901111999888",
                "cost_price_paise": 4000,
                "default_selling_price_paise": 6000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 6000,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        prod_id = prod["id"]
        opt_id = prod["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert bill_res.status_code == 201
        bill_id = bill_res.json()["id"]

        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1000},
        )
        assert line_res.status_code == 200

        chk_res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 6000},
        )
        assert chk_res.status_code == 200

        current_prod = (await client.get(f"/api/v1/products/{prod_id}", headers=headers)).json()
        patch_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={
                **headers,
                "If-Match": f'"{current_prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "name": "Renamed rice",
                "selling_options": [
                    {
                        "id": opt_id,
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 9999,
                        "priced_base_quantity": 1000,
                        "is_active": True,
                    }
                ],
            },
        )
        assert patch_res.status_code == 200

        historical = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        line = historical.json()["lines"][0]
        assert line["product_name"] == "Original rice"
        assert line["unit_price_paise"] == 6000
