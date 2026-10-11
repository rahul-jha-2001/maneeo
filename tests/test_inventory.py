import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_stock_adjustments_and_idempotency() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap owner & store
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner",
            phone="+919777777777",
            store_name="Inventory Test Store",
        )

        # Create product with 10 pieces opening stock
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Organic Soap",
                "barcode": "SOAP001",
                "cost_price_paise": 800,
                "default_selling_price_paise": 1000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 10,
                "selling_options": [
                    {
                        "label": "1 piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod_id = prod_res.json()["id"]

        # Missing Idempotency-Key -> 400
        no_key_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers=headers,
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert no_key_res.status_code == 400
        assert no_key_res.json()["error"]["code"] == "idempotency_key_required"

        # Invalid Idempotency-Key -> 400
        bad_key_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": "not-a-uuid"},
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert bad_key_res.status_code == 400
        assert bad_key_res.json()["error"]["code"] == "invalid_idempotency_key"

        # 1. Addition of 5 pieces with Idempotency Key 1
        key1 = str(uuid.uuid4())
        add_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": key1},
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert add_res.status_code == 200
        add_data = add_res.json()
        assert add_data["previous_stock_base_quantity"] == 10
        assert add_data["new_stock_base_quantity"] == 15
        assert add_data["ledger_entry"]["type"] == "addition"

        # 2. Replay with exact same key1 and payload -> returns same result without double add
        replay_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": key1},
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["new_stock_base_quantity"] == 15

        # 3. Reusing key1 with DIFFERENT payload -> 409 idempotency conflict
        conflict_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": key1},
            json={
                "delta_base_quantity": 8,
                "type": "addition",
                "reason": "Different payload",
            },
        )
        assert conflict_res.status_code == 409
        assert conflict_res.json()["error"]["code"] == "idempotency_conflict"

        # 4. Negative correction without reason -> rejected with 422
        bad_corr = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -2,
                "type": "correction",
                "reason": "",
            },
        )
        assert bad_corr.status_code == 422

        # Database-backed text limits must be enforced at the API boundary.
        # Otherwise an oversized mobile payload reaches PostgreSQL as a 500.
        oversized_reason = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": 1,
                "type": "addition",
                "reason": "x" * 256,
            },
        )
        assert oversized_reason.status_code == 422

        # 5. Negative correction with reason -> reduces stock
        corr_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -3,
                "type": "correction",
                "reason": "Damaged items discarded",
            },
        )
        assert corr_res.status_code == 200
        assert corr_res.json()["previous_stock_base_quantity"] == 15
        assert corr_res.json()["new_stock_base_quantity"] == 12

        # 6. Adjustment resulting in negative stock -> rejected, leaves stock at 12
        excessive = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -20,
                "type": "correction",
                "reason": "Trying to reduce beyond zero",
            },
        )
        assert excessive.status_code == 422
        assert "negative stock" in excessive.json()["error"]["message"]

        # 7. Check ledger history
        ledger_res = await client.get(
            f"/api/v1/products/{prod_id}/ledger",
            headers=headers,
        )
        assert ledger_res.status_code == 200
        entries = ledger_res.json()
        assert len(entries) == 3  # opening (10), addition (5), correction (-3)
        assert entries[0]["type"] == "correction"
        assert entries[0]["delta_base_quantity"] == -3
        assert entries[1]["type"] == "addition"
        assert entries[1]["delta_base_quantity"] == 5
        assert entries[2]["type"] == "opening"
        assert entries[2]["delta_base_quantity"] == 10
