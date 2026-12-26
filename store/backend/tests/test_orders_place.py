import asyncio
import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, update

from src.catalog.models import Product
from src.customers.models import Customer
from src.orders.committed import available_by_product, committed_by_product
from src.orders.schemas import PlaceOrderLine, PlaceOrderRequest, RemarkRequest
from src.orders.service import OrderService
from src.shared.database import async_session_factory
from src.shared.errors import (
    DeliveryAddressRequiredException,
    EmptyOrderException,
    InvalidFixedQuantityException,
    ProductInactiveException,
)
from src.shared.transaction_locks import acquire_text_advisory_locks
from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product
from tests.orders_flow import act, api, place, rice_pack, store, sugar
from tests.orders_helpers import place_test_order, register_member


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


# --- remaining place / list / lookup coverage (orders plan Task 3, fixes plan Task 1) -------


def _request(
    lines: list[tuple[uuid.UUID, uuid.UUID, int]],
    *,
    fulfilment: str = "pickup",
    address: str | None = None,
    phone: str = "+919811100001",
    name: str = "Asha",
) -> PlaceOrderRequest:
    return PlaceOrderRequest(
        customer_phone=phone,
        customer_name=name,
        fulfilment=fulfilment,  # type: ignore[arg-type]
        delivery_address=address,
        conversation_id=None,
        lines=[
            PlaceOrderLine(product_id=p, selling_option_id=o, base_quantity=q) for p, o, q in lines
        ],
    )


async def _place_raw(store_id: str, request: PlaceOrderRequest) -> None:
    async with async_session_factory() as s:
        await OrderService.place(s, store_id=uuid.UUID(store_id), request=request)
        await s.commit()


@pytest.mark.asyncio
async def test_place_rejects_empty_inactive_and_partial_packs() -> None:
    async with api() as c:
        sid, h = await store(c)
        loose = await sugar(c, h)
        packs = await rice_pack(c, h)

        with pytest.raises(EmptyOrderException):
            await _place_raw(sid, _request([]))
        with pytest.raises(InvalidFixedQuantityException):
            await _place_raw(sid, _request([(packs[0], packs[1], 1500)]))  # 1.5 packs of 1 kg
        async with async_session_factory() as s:
            await s.execute(update(Product).where(Product.id == loose[0]).values(is_active=False))
            await s.commit()
        with pytest.raises(ProductInactiveException):
            await _place_raw(sid, _request([(loose[0], loose[1], 1000)]))

        assert (await c.get("/api/v1/orders", headers=h)).json()["items"] == []


@pytest.mark.asyncio
async def test_delivery_needs_an_address() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)

        for blank in (None, "   "):
            with pytest.raises(DeliveryAddressRequiredException):
                await _place_raw(
                    sid, _request([(pid, oid, 1000)], fulfilment="delivery", address=blank)
                )

        order_id = await place(
            sid, [(pid, oid, 1000)], fulfilment="delivery", address="  12 MG Road  "
        )
        assert (await c.get(f"/api/v1/orders/{order_id}", headers=h)).json()[
            "delivery_address"
        ] == "12 MG Road"


@pytest.mark.asyncio
async def test_committed_counts_only_accepted_orders() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        accepted_id = await place(sid, [(pid, oid, 1500)])
        await place(sid, [(pid, oid, 700)])  # stays placed
        assert (await act(c, h, accepted_id, "accept")).status_code == 200

        async with async_session_factory() as s:
            assert await committed_by_product(s, store_id=uuid.UUID(sid)) == {pid: 1500}
            available = await available_by_product(
                s, store_id=uuid.UUID(sid), product_ids=iter([pid])
            )
            assert available == {pid: 100000 - 1500}  # a one-shot iterator must work too


@pytest.mark.asyncio
async def test_list_is_oldest_first_filters_by_status_and_pages() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        ids = [await place(sid, [(pid, oid, 100)]) for _ in range(3)]
        assert (await act(c, h, ids[1], "accept")).status_code == 200

        everything = (await c.get("/api/v1/orders", headers=h)).json()["items"]
        assert [i["id"] for i in everything] == [str(i) for i in ids]
        assert everything[0]["line_count"] == 1

        placed = (await c.get("/api/v1/orders?status=placed", headers=h)).json()["items"]
        assert [i["id"] for i in placed] == [str(ids[0]), str(ids[2])]
        both = (await c.get("/api/v1/orders?status=placed&status=accepted", headers=h)).json()
        assert len(both["items"]) == 3

        first = (await c.get("/api/v1/orders?limit=2", headers=h)).json()
        assert [i["id"] for i in first["items"]] == [str(ids[0]), str(ids[1])]
        cursor = first["next_cursor"]
        assert cursor and not set(cursor) & set("+/=")  # safe in a query string as is
        rest = (await c.get(f"/api/v1/orders?limit=2&cursor={cursor}", headers=h)).json()
        assert [i["id"] for i in rest["items"]] == [str(ids[2])]
        assert rest["next_cursor"] is None


@pytest.mark.asyncio
async def test_customer_lookups_for_the_bot() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        ids = [await place(sid, [(pid, oid, 100)]) for _ in range(4)]
        other = await place(sid, [(pid, oid, 100)], phone="+919811100002")
        # ids[0] completed, ids[1] completed later, ids[2] declined, ids[3] accepted
        for order_id in (ids[0], ids[1]):
            accept = await act(c, h, order_id, "accept")
            pack = await act(
                c,
                h,
                order_id,
                "pack",
                {
                    "lines": [
                        {
                            "order_line_id": accept.json()["lines"][0]["id"],
                            "packed_base_quantity": 100,
                            "confirmed_by": "scan",
                        }
                    ]
                },
            )
            assert pack.status_code == 200, pack.text
            assert (await act(c, h, order_id, "hand-over")).status_code == 200
            paid = await act(
                c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 10000}
            )
            assert paid.status_code == 200, paid.text
        assert (await act(c, h, ids[2], "decline", {"remark": "nahi"})).status_code == 200
        assert (await act(c, h, ids[3], "accept")).status_code == 200

        async with async_session_factory() as s:
            store_id = uuid.UUID(sid)
            open_orders = await OrderService.open_orders_for(
                s, store_id=store_id, customer_phone="9811100001"
            )
            recent = await OrderService.recent_completed_for(
                s, store_id=store_id, customer_phone="+919811100001"
            )
            latest = await OrderService.recent_completed_for(
                s, store_id=store_id, customer_phone="+919811100001", limit=1
            )
            nobody = await OrderService.open_orders_for(
                s, store_id=store_id, customer_phone="+919899999999"
            )

        assert [o.id for o in open_orders] == [ids[3]]
        assert [o.id for o in recent] == [ids[1], ids[0]]  # newest first
        assert [o.id for o in latest] == [ids[1]]
        assert nobody == [] and other not in [o.id for o in open_orders]


@pytest.mark.asyncio
async def test_open_orders_are_oldest_first() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        ids = [await place(sid, [(pid, oid, 100)]) for _ in range(3)]
        assert (await act(c, h, ids[0], "accept")).status_code == 200

        async with async_session_factory() as s:
            found = await OrderService.open_orders_for(
                s, store_id=uuid.UUID(sid), customer_phone="+919811100001"
            )

        assert [o.id for o in found] == ids


@pytest.mark.asyncio
async def test_other_store_cannot_read_the_order() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1000)])
        _, other_headers = await store(c, uid="other-owner", phone="+919800000098")

        r = await c.get(f"/api/v1/orders/{order_id}", headers=other_headers)
        listing = (await c.get("/api/v1/orders", headers=other_headers)).json()["items"]

        assert r.status_code == 404 and r.json()["error"]["code"] == "order_not_found"
        assert listing == []


@pytest.mark.asyncio
async def test_inventory_role_cannot_read_orders_and_cashier_can() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1000)])
        inventory = await register_member(
            c, owner_headers=h, uid="inv-3", phone="+919800000301", role="inventory"
        )
        cashier = await register_member(
            c, owner_headers=h, uid="cash-3", phone="+919800000302", role="cashier"
        )

        assert (await c.get("/api/v1/orders", headers=inventory)).status_code == 403
        assert (await c.get(f"/api/v1/orders/{order_id}", headers=inventory)).status_code == 403
        assert (await c.get("/api/v1/orders", headers=cashier)).status_code == 200
        assert (await c.get(f"/api/v1/orders/{order_id}", headers=cashier)).status_code == 200


@pytest.mark.asyncio
async def test_place_keeps_an_existing_customer_name() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        await place(sid, [(pid, oid, 100)], name="Asha Didi")  # the name the shop knows
        await place(sid, [(pid, oid, 100)], name="Asha")
        await place(sid, [(pid, oid, 100)], name="   ")
        await place(sid, [(pid, oid, 100)], phone="+919811100009", name="  ")

        async with async_session_factory() as s:
            rows = await s.execute(select(Customer.phone_number, Customer.display_name))
            names = dict(rows.all())

        assert names["+919811100001"] == "Asha Didi"
        assert names["+919811100009"] == "+919811100009"  # a new customer with no name


@pytest.mark.asyncio
async def test_place_after_another_store_write_does_not_deadlock() -> None:
    """A bot transaction writes rows that reference the store (chat history) before
    placing. Two of those at once must both finish."""
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
    store_id = uuid.UUID(sid)

    async def bot_turn(phone: str) -> None:
        async with async_session_factory() as s:
            s.add(Customer(store_id=store_id, phone_number=phone, display_name="Chat"))
            await s.flush()  # holds a key-share lock on the store row
            await asyncio.sleep(0.3)  # both turns now hold it
            await OrderService.place(
                s, store_id=store_id, request=_request([(pid, oid, 100)], phone=phone)
            )
            await s.commit()

    await asyncio.wait_for(
        asyncio.gather(bot_turn("+919811100021"), bot_turn("+919811100022")), timeout=20
    )

    async with api() as c:
        assert len((await c.get("/api/v1/orders", headers=h)).json()["items"]) == 2


def test_remark_is_trimmed_before_the_length_check() -> None:
    assert RemarkRequest(remark="  " + "a" * 500 + "  ").remark == "a" * 500


@pytest.mark.asyncio
async def test_place_upgrades_a_phone_number_placeholder_name() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        await place(sid, [(pid, oid, 100)], phone="+919811100031", name="  ")  # named by phone
        await place(sid, [(pid, oid, 100)], phone="+919811100031", name="Ravi")

        async with async_session_factory() as s:
            name = await s.scalar(
                select(Customer.display_name).where(Customer.phone_number == "+919811100031")
            )

        assert name == "Ravi"


@pytest.mark.asyncio
async def test_place_waits_for_a_customer_being_saved_elsewhere() -> None:
    """The counter is saving this phone with the shop's name right now: place must wait
    for it and then keep that name, not overwrite it with the chat name."""
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
    store_id = uuid.UUID(sid)
    phone = "+919811100041"

    async with async_session_factory() as counter:
        await acquire_text_advisory_locks(counter, [f"customer:{store_id}:{phone}"])
        counter.add(Customer(store_id=store_id, phone_number=phone, display_name="Ravi Bhaiya"))
        await counter.flush()
        placing = asyncio.create_task(
            _place_raw(sid, _request([(pid, oid, 100)], phone=phone, name="Ravi Kumar"))
        )
        await asyncio.sleep(0.5)  # place is now waiting for the counter
        assert not placing.done()
        await counter.commit()

    await asyncio.wait_for(placing, timeout=10)
    async with async_session_factory() as s:
        names = (
            await s.scalars(select(Customer.display_name).where(Customer.phone_number == phone))
        ).all()

    assert names == ["Ravi Bhaiya"]
