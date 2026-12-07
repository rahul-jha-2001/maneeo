import asyncio
import uuid

import pytest
from httpx import ASGITransport, AsyncClient, Response

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_concurrent_checkout_insufficient_stock_prevents_overselling() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Bootstrap store and set stock_policy='block' to test oversell prevention
        token, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="concurrency-owner",
            phone="+919876540001",
            store_name="Race Mart",
        )
        policy_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "block"},
        )
        assert policy_res.status_code == 200, policy_res.text

        # 2. Create product with EXACTLY 1 unit of stock
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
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
        b1_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b1 = b1_res.json()
        b1_id = b1["id"]
        b1_add = await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{b1["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )
        b1_version = b1_add.json()["version"]

        b2_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b2 = b2_res.json()
        b2_id = b2["id"]
        b2_add = await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{b2["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )
        b2_version = b2_add.json()["version"]

        # 4. Concurrently attempt to complete both bills
        async def complete_checkout(bill_id: str, version: int) -> Response:
            async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
                return await c.post(
                    f"/api/v1/bills/{bill_id}/checkout",
                    headers={
                        "Authorization": f"Bearer {token}",
                        "X-Store-ID": store_id,
                        "If-Match": f'"{version}"',
                        "Idempotency-Key": str(uuid.uuid4()),
                    },
                    json={"method": "cash", "amount_tendered_paise": 100000},
                )

        resp1, resp2 = await asyncio.gather(
            complete_checkout(b1_id, b1_version),
            complete_checkout(b2_id, b2_version),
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
        # 1. Bootstrap store
        token, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="deadlock-owner",
            phone="+919876540002",
            store_name="Deadlock Mart",
        )

        # 2. Create two products with ample stock
        p1_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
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
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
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
        b1_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b1 = b1_res.json()
        b1_id = b1["id"]
        b1_line1 = await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{b1["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt1_id, "base_quantity": 5},
        )
        b1_line2 = await client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{b1_line1.json()["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt2_id, "base_quantity": 5},
        )
        b1_version = b1_line2.json()["version"]

        # 4. Create Bill 2 adding Beta then Alpha (opposite order in lines)
        b2_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b2 = b2_res.json()
        b2_id = b2["id"]
        b2_line1 = await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{b2["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt2_id, "base_quantity": 5},
        )
        b2_line2 = await client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{b2_line1.json()["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt1_id, "base_quantity": 5},
        )
        b2_version = b2_line2.json()["version"]

        # 5. Complete both bills concurrently
        async def complete_checkout(bill_id: str, version: int) -> Response:
            async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
                return await c.post(
                    f"/api/v1/bills/{bill_id}/checkout",
                    headers={
                        "Authorization": f"Bearer {token}",
                        "X-Store-ID": store_id,
                        "If-Match": f'"{version}"',
                        "Idempotency-Key": str(uuid.uuid4()),
                    },
                    json={"method": "cash", "amount_tendered_paise": 100000},
                )

        resp1, resp2 = await asyncio.gather(
            complete_checkout(b1_id, b1_version),
            complete_checkout(b2_id, b2_version),
        )

        assert resp1.status_code == 200
        assert resp2.status_code == 200
        assert resp1.json()["status"] == "completed"
        assert resp2.json()["status"] == "completed"


@pytest.mark.asyncio
async def test_concurrent_bootstrap_same_uid_different_keys_serializes_cleanly() -> None:
    uid = f"concurrent-user-{uuid.uuid4().hex[:8]}"
    phone = f"+9198{uuid.uuid4().int % 100000000:08d}"
    display_name = "Serialized Bootstrap User"

    async def do_bootstrap(key: uuid.UUID) -> Response:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
            return await c.post(
                "/api/v1/auth/bootstrap",
                headers={
                    "Authorization": f"Bearer fake-token:{uid}:{phone}",
                    "Idempotency-Key": str(key),
                },
                json={"display_name": display_name},
            )

    k1, k2 = uuid.uuid4(), uuid.uuid4()
    r1, r2 = await asyncio.gather(do_bootstrap(k1), do_bootstrap(k2))

    assert r1.status_code == 200
    assert r2.status_code == 200

    u1 = r1.json()["user"]
    u2 = r2.json()["user"]
    assert u1["id"] == u2["id"]
    assert u1["firebase_uid"] == uid

    new_user_flags = sorted([r1.json()["is_new_user"], r2.json()["is_new_user"]])
    assert new_user_flags == [False, True]


@pytest.mark.asyncio
async def test_concurrent_bootstrap_different_uids_same_phone_yields_conflict() -> None:
    uid_a = f"concurrent-a-{uuid.uuid4().hex[:8]}"
    uid_b = f"concurrent-b-{uuid.uuid4().hex[:8]}"
    same_phone = f"+9198{uuid.uuid4().int % 100000000:08d}"

    async def do_bootstrap(uid: str, display_name: str) -> Response:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
            return await c.post(
                "/api/v1/auth/bootstrap",
                headers={
                    "Authorization": f"Bearer fake-token:{uid}:{same_phone}",
                    "Idempotency-Key": str(uuid.uuid4()),
                },
                json={"display_name": display_name},
            )

    r1, r2 = await asyncio.gather(
        do_bootstrap(uid_a, "User A"),
        do_bootstrap(uid_b, "User B"),
    )

    statuses = sorted([r1.status_code, r2.status_code])
    assert statuses == [200, 409], f"Unexpected statuses: {r1.status_code}, {r2.status_code}"

    failed = r1 if r1.status_code == 409 else r2
    assert failed.json()["error"]["code"] == "phone_number_conflict"
