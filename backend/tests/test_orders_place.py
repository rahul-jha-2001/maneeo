import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product
from tests.orders_helpers import place_test_order


@pytest.mark.asyncio
async def test_place_creates_order_lines_event_and_customer() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="p1", phone="+919876543210")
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
        order_id = await place_test_order(
            store_id, [(pid, oid, 1500)], fulfilment="pickup", phone="+919811100001", name="Asha"
        )
        r = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        assert r.status_code == 200
        b = r.json()
        assert b["status"] == "placed" and b["number"] == 1
        assert b["placed_total_paise"] == 22500
        assert b["lines"][0]["unit_price_paise"] == 15000
        assert b["customer"]["phone_number"] == "+919811100001"
        assert [e["to_status"] for e in b["events"]] == ["placed"]


@pytest.mark.asyncio
async def test_order_numbers_are_per_store() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, sid1, h1 = await bootstrap_test_store(
            client, uid="p2a", phone="+919876543211", store_name="S1"
        )
        _, sid2, h2 = await bootstrap_test_store(
            client, uid="p2b", phone="+919876543212", store_name="S2"
        )
        pid1, oid1 = await create_product(
            client,
            h1,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        pid2, oid2 = await create_product(
            client,
            h2,
            name="Sugar",
            base_unit="gram",
            units_per_input=1000,
            price_paise=15000,
            opening_stock=100000,
            kind="measured",
        )
        o1 = await place_test_order(sid1, [(pid1, oid1, 1000)], fulfilment="pickup")
        o2 = await place_test_order(sid2, [(pid2, oid2, 1000)], fulfilment="pickup")
        r1 = await client.get(f"/api/v1/orders/{o1}", headers=h1)
        r2 = await client.get(f"/api/v1/orders/{o2}", headers=h2)
        assert r1.json()["number"] == 1 and r2.json()["number"] == 1


@pytest.mark.asyncio
async def test_lookups_normalise_the_phone() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="p3", phone="+919876543213")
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
        order_id = await place_test_order(
            store_id, [(pid, oid, 1500)], fulfilment="pickup", phone="+919811100001"
        )
        from src.orders.service import OrderService
        from src.shared.database import async_session_factory

        async with async_session_factory() as db:
            res = await OrderService.open_orders_for(
                db, store_id=uuid.UUID(str(store_id)), customer_phone="9811100001"
            )
            assert [o.id for o in res] == [order_id]


@pytest.mark.asyncio
async def test_list_rejects_a_bad_cursor_and_unknown_status() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="p4", phone="+919876543214")
        r = await client.get("/api/v1/orders?cursor=xyz", headers=headers)
        assert r.json()["error"]["code"] == "invalid_cursor"
        r2 = await client.get("/api/v1/orders?status=shipped", headers=headers)
        assert r2.json()["error"]["code"] == "invalid_status"


@pytest.mark.asyncio
async def test_pickup_order_drops_an_address_and_long_address_is_422() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=__import__("src.main", fromlist=["app"]).app),
        base_url="http://test",
    ) as client:
        _, store_id, headers = await bootstrap_test_store(client, uid="p5", phone="+919876543215")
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
        # pickup with address -> address dropped
        oid2 = await place_test_order(
            store_id, [(pid, oid, 1000)], fulfilment="pickup", address="some addr"
        )
        r = await client.get(f"/api/v1/orders/{oid2}", headers=headers)
        assert r.json()["delivery_address"] is None
        # long address -> 422
        long_addr = "a" * 501
        # place directly via API not available; test schema validation via PlaceOrderRequest
        import pydantic

        from src.orders.schemas import PlaceOrderLine, PlaceOrderRequest

        try:
            PlaceOrderRequest(
                customer_phone="+919811100001",
                customer_name="A",
                fulfilment="delivery",
                delivery_address=long_addr,
                lines=[PlaceOrderLine(product_id=pid, selling_option_id=oid, base_quantity=1000)],
            )
            raise AssertionError("expected validation error")
        except pydantic.ValidationError:
            pass
