import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product
from tests.orders_helpers import place_test_order


@pytest.mark.asyncio
async def test_pack_smoke() -> None:
    async with AsyncClient(transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="pk1", phone="+919800000011")
        pid, oid = await create_product(client, headers, name="Sugar", base_unit="gram", units_per_input=1000, price_paise=15000, opening_stock=100000, kind="measured")
        order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
        g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        v = g.headers["ETag"].strip('"')
        await client.post(f"/api/v1/orders/{order_id}/accept", headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": str(uuid.uuid4())}, json={})
        g2 = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        v2 = g2.headers["ETag"].strip('"')
        ol_id = g2.json()["lines"][0]["id"]
        pr = await client.post(f"/api/v1/orders/{order_id}/pack", headers={**headers, "If-Match": f'"{v2}"', "Idempotency-Key": str(uuid.uuid4())}, json={"lines": [{"order_line_id": ol_id, "packed_base_quantity": 1520, "confirmed_by": "scan"}]})
        assert pr.status_code == 200, pr.text
        assert pr.json()["bill_total_paise"] == 22800
        assert pr.json()["status"] == "packed"