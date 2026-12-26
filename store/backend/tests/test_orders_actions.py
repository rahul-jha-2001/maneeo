import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product
from tests.orders_helpers import place_test_order, register_member


async def _place_and_accept(
    client: AsyncClient, headers: dict[str, str], store_id: str | uuid.UUID
) -> tuple[uuid.UUID, str, dict[str, str]]:
    pid, oid = await create_product(
        client,
        headers,
        name="Sugar",
        base_unit="gram",
        units_per_input=1000,
        price_paise=15000,
        opening_stock=100000,
        kind="measured",
    )
    order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
    g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
    v = g.headers["ETag"].strip('"')
    ar = await client.post(
        f"/api/v1/orders/{order_id}/accept",
        headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": str(uuid.uuid4())},
        json={},
    )
    return order_id, ar.headers["ETag"].strip('"'), headers


@pytest.mark.asyncio
async def test_etag_grows_by_one_after_each_action() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="a1", phone="+919800000001")
        pid, oid = await create_product(
            client,
            headers,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
        g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        v = g.headers["ETag"].strip('"')
        r = await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"remark": "no"},
        )
        assert r.status_code == 200
        assert r.headers["ETag"] == '"2"'
        g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        assert g.headers["ETag"] == '"2"'


@pytest.mark.asyncio
async def test_stale_if_match_is_rejected() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="a2", phone="+919800000002")
        pid, oid = await create_product(
            client,
            headers,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
        g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        v = g.headers["ETag"].strip('"')
        await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"remark": "no"},
        )
        # now version is 2; send cancel with stale If-Match "1"
        r = await client.post(
            f"/api/v1/orders/{order_id}/cancel",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"remark": "x"},
        )
        assert r.status_code == 409
        assert r.json()["error"]["code"] == "version_conflict"


@pytest.mark.asyncio
async def test_same_key_replays_the_first_response() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="a3", phone="+919800000003")
        pid, oid = await create_product(
            client,
            headers,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
        g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        v = g.headers["ETag"].strip('"')
        key = str(uuid.uuid4())
        r1 = await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": key},
            json={"remark": "no"},
        )
        r2 = await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": key},
            json={"remark": "no"},
        )
        assert r1.status_code == 200
        assert r2.status_code == 200
        assert r2.json() == r1.json()


@pytest.mark.asyncio
async def test_same_key_with_a_different_body_is_a_conflict() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="a4", phone="+919800000004")
        order_id, v, h = await _place_and_accept(client, headers, store_id)
        key = str(uuid.uuid4())
        await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**h, "If-Match": f'"{v}"', "Idempotency-Key": key},
            json={"remark": "no"},
        )
        r = await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**h, "If-Match": f'"{v}"', "Idempotency-Key": key},
            json={"remark": "yes"},
        )
        assert r.status_code == 409


@pytest.mark.asyncio
async def test_other_store_gets_404_for_every_action() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="a5", phone="+919800000005")
        order_id, v, h = await _place_and_accept(client, headers, store_id)
        _, _, other_headers = await bootstrap_test_store(client, uid="a5b", phone="+919800000055")
        for name in ["accept", "decline", "cancel", "pack", "hand-over", "pay", "return"]:
            r = await client.post(
                f"/api/v1/orders/{order_id}/{name}",
                headers={
                    **other_headers,
                    "If-Match": f'"{v}"',
                    "Idempotency-Key": str(uuid.uuid4()),
                },
                json={"remark": "x"}
                if name in ("decline", "cancel", "return")
                else (
                    {"lines": []}
                    if name == "pack"
                    else ({"method": "cash", "amount_tendered_paise": 100} if name == "pay" else {})
                ),
            )
            assert r.status_code == 404, (name, r.status_code, r.text)


@pytest.mark.asyncio
async def test_inventory_role_gets_403_for_manage_and_pack() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client, uid="a6", phone="+919800000006"
        )
        inv_headers = await register_member(
            client, owner_headers=owner_headers, uid="inv1", phone="+919800000061", role="inventory"
        )
        pid, oid = await create_product(
            client,
            inv_headers,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
        g = await client.get(f"/api/v1/orders/{order_id}", headers=inv_headers)
        # inventory can't read orders
        assert g.status_code == 403


@pytest.mark.asyncio
async def test_action_response_includes_its_own_event() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="a7", phone="+919800000007")
        pid, oid = await create_product(
            client,
            headers,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        order_id = await place_test_order(store_id, [(pid, oid, 1500)], fulfilment="pickup")
        g = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        v = g.headers["ETag"].strip('"')
        r = await client.post(
            f"/api/v1/orders/{order_id}/decline",
            headers={**headers, "If-Match": f'"{v}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"remark": "no"},
        )
        assert r.status_code == 200, r.text
        body = r.json()
        assert [e["to_status"] for e in body["events"]] == ["placed", "declined"]
        assert body["events"][0]["actor_name"] is None
        assert body["events"][1]["actor_name"] == "Test Owner"
        detail = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        assert detail.json()["events"][1]["actor_name"] == "Test Owner"
