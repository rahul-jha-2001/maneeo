import asyncio
import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app


@pytest.mark.asyncio
async def test_concurrent_checkout_insufficient_stock_prevents_overselling() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Register & setup store
        unique_phone = f"+9198{uuid.uuid4().int % 100000000:08d}"
        reg_res = await client.post(
            "/api/v1/auth/register",
            headers={"Idempotency-Key": str(uuid.uuid4())},
            json={
                "phone_number": unique_phone,
                "password": "Password12345!",
                "name": "Concurrency Owner",
                "store_name": "Race Mart",
            },
        )
        assert reg_res.status_code == 201
        token = reg_res.json()["access_token"]
        store_id = reg_res.json()["store"]["id"]
        headers = {"Authorization": f"Bearer {token}", "X-Store-ID": store_id}

        # 2. Create product with EXACTLY 1 unit of stock
        prod_res = await client.post(
            "/api/v1/products",
            headers=headers,
            json={
                "name": "Limited Edition Watch",
                "cost_price_paise": 50000,
                "default_selling_price_paise": 99000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 1,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 99000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod_data = prod_res.json()
        prod_id = prod_data["id"]
        opt_id = prod_data["selling_options"][0]["id"]

        # 3. Create two independent draft bills, each requesting 1 piece
        b1_res = await client.post("/api/v1/bills", headers=headers)
        b1_id = b1_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers=headers,
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

        b2_res = await client.post("/api/v1/bills", headers=headers)
        b2_id = b2_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers=headers,
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

        # 4. Concurrently attempt to complete both bills
        async def complete_checkout(bill_id: str):
            async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
                return await c.post(
                    f"/api/v1/bills/{bill_id}/complete",
                    headers={
                        "Authorization": f"Bearer {token}",
                        "X-Store-ID": store_id,
                        "Idempotency-Key": str(uuid.uuid4()),
                    },
                )

        resp1, resp2 = await asyncio.gather(
            complete_checkout(b1_id),
            complete_checkout(b2_id),
        )

        status_codes = sorted([resp1.status_code, resp2.status_code])
        # Exactly one must succeed (200), and the other must fail (409 insufficient_stock)
        assert status_codes == [200, 409], (
            f"Unexpected statuses: {resp1.status_code}, {resp2.status_code}"
        )

        failed_resp = resp1 if resp1.status_code == 409 else resp2
        assert failed_resp.json()["error"]["code"] == "insufficient_stock"

        # 5. Stock must be exactly 0, never negative
        refreshed_prod = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert refreshed_prod.json()["stock_base_quantity"] == 0

        # Exactly 1 sale ledger entry should exist
        ledger_res = await client.get(f"/api/v1/products/{prod_id}/ledger", headers=headers)
        sales = [e for e in ledger_res.json() if e["type"] == "sale"]
        assert len(sales) == 1


@pytest.mark.asyncio
async def test_concurrent_checkout_deadlock_prevention() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Register & setup store
        unique_phone = f"+9198{uuid.uuid4().int % 100000000:08d}"
        reg_res = await client.post(
            "/api/v1/auth/register",
            headers={"Idempotency-Key": str(uuid.uuid4())},
            json={
                "phone_number": unique_phone,
                "password": "Password12345!",
                "name": "Deadlock Owner",
                "store_name": "Deadlock Mart",
            },
        )
        assert reg_res.status_code == 201
        token = reg_res.json()["access_token"]
        store_id = reg_res.json()["store"]["id"]
        headers = {"Authorization": f"Bearer {token}", "X-Store-ID": store_id}

        # 2. Create two products with ample stock
        p1_res = await client.post(
            "/api/v1/products",
            headers=headers,
            json={
                "name": "Item Alpha",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "base_unit": "piece",
                "opening_stock_base_quantity": 100,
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
        opt1_id = p1_res.json()["selling_options"][0]["id"]

        p2_res = await client.post(
            "/api/v1/products",
            headers=headers,
            json={
                "name": "Item Beta",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "base_unit": "piece",
                "opening_stock_base_quantity": 100,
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
        opt2_id = p2_res.json()["selling_options"][0]["id"]

        # 3. Create Bill 1 adding Alpha then Beta
        b1_res = await client.post("/api/v1/bills", headers=headers)
        b1_id = b1_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers=headers,
            json={"selling_option_id": opt1_id, "base_quantity": 5},
        )
        await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers=headers,
            json={"selling_option_id": opt2_id, "base_quantity": 5},
        )

        # 4. Create Bill 2 adding Beta then Alpha (opposite order in lines)
        b2_res = await client.post("/api/v1/bills", headers=headers)
        b2_id = b2_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers=headers,
            json={"selling_option_id": opt2_id, "base_quantity": 5},
        )
        await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers=headers,
            json={"selling_option_id": opt1_id, "base_quantity": 5},
        )

        # 5. Complete both bills concurrently
        async def complete_checkout(bill_id: str):
            async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
                return await c.post(
                    f"/api/v1/bills/{bill_id}/complete",
                    headers={
                        "Authorization": f"Bearer {token}",
                        "X-Store-ID": store_id,
                        "Idempotency-Key": str(uuid.uuid4()),
                    },
                )

        resp1, resp2 = await asyncio.gather(
            complete_checkout(b1_id),
            complete_checkout(b2_id),
        )

        assert resp1.status_code == 200
        assert resp2.status_code == 200
        assert resp1.json()["status"] == "completed"
        assert resp2.json()["status"] == "completed"
