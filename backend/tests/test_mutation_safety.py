import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_mutation_safety_preconditions_and_idempotency_headers() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="mutation-safety-owner",
            phone="+919876540099",
            store_name="Precondition Store",
        )

        # 1. Product creation missing Idempotency-Key -> 400
        res = await client.post(
            "/api/v1/products",
            headers=headers,
            json={
                "name": "Safety Item",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert res.status_code == 400
        assert res.json()["error"]["code"] == "idempotency_key_required"

        # Valid create
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Safety Item",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "base_unit": "piece",
                "opening_stock_base_quantity": 10,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        prod_id = prod["id"]
        opt_id = prod["selling_options"][0]["id"]

        # 2. Product update missing If-Match -> 428
        res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "New Name"},
        )
        assert res.status_code == 428
        assert res.json()["error"]["code"] == "precondition_required"

        # 3. Product update invalid If-Match -> 400
        res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4()), "If-Match": "invalid-str"},
            json={"name": "New Name"},
        )
        assert res.status_code == 400
        assert res.json()["error"]["code"] == "invalid_if_match"

        # 4. Draft creation missing Idempotency-Key -> 400
        res = await client.post(
            "/api/v1/bills",
            headers=headers,
        )
        assert res.status_code == 400
        assert res.json()["error"]["code"] == "idempotency_key_required"

        # Create valid draft
        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert bill_res.status_code == 201
        bill = bill_res.json()
        bill_id = bill["id"]

        # 5. Add line missing If-Match -> 428
        res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )
        assert res.status_code == 428
        assert res.json()["error"]["code"] == "precondition_required"

        # Add line successfully
        add_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )
        assert add_res.status_code == 200
        updated_bill = add_res.json()
        line_id = updated_bill["lines"][0]["id"]
        v2 = updated_bill["version"]

        # 6. Update line quantity missing If-Match -> 428
        res = await client.patch(
            f"/api/v1/bills/{bill_id}/lines/{line_id}",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"base_quantity": 2},
        )
        assert res.status_code == 428
        assert res.json()["error"]["code"] == "precondition_required"

        # 7. Cancel bill missing If-Match -> 428
        res = await client.post(
            f"/api/v1/bills/{bill_id}/cancel",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert res.status_code == 428
        assert res.json()["error"]["code"] == "precondition_required"

        # 8. Checkout bill missing If-Match -> 428
        res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 50000},
        )
        assert res.status_code == 428
        assert res.json()["error"]["code"] == "precondition_required"

        # 9. Checkout bill with valid If-Match -> 200
        res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": f'"{v2}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 50000},
        )
        assert res.status_code == 200
        assert res.json()["status"] == "completed"


@pytest.mark.asyncio
async def test_delete_product_replay_is_idempotent() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="mutation-delete-owner",
            phone="+919876540098",
            store_name="Delete Idempotency Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Deletable Item",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        prod_id = prod["id"]
        v1 = prod["version"]

        delete_key = str(uuid.uuid4())
        del1 = await client.delete(
            f"/api/v1/products/{prod_id}",
            headers={
                **headers,
                "If-Match": f'"{v1}"',
                "Idempotency-Key": delete_key,
            },
        )
        assert del1.status_code == 204

        # Replay same delete with same key and If-Match
        del2 = await client.delete(
            f"/api/v1/products/{prod_id}",
            headers={
                **headers,
                "If-Match": f'"{v1}"',
                "Idempotency-Key": delete_key,
            },
        )
        assert del2.status_code == 204

        # Product is indeed gone
        get_res = await client.get(
            f"/api/v1/products/{prod_id}",
            headers=headers,
        )
        assert get_res.status_code == 404
