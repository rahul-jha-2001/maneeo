import uuid

from tests.bot_flow import bot_headers, create_bot_key
from tests.orders_flow import (
    act,
    api,
    packed,
    place,
    store,
    sugar,
)


async def complete_order(
    client,
    headers,
    store_id: str,
    *,
    phone: str = "+919811100005",
    name: str = "Asha",
) -> uuid.UUID:
    pid, oid = await sugar(client, headers)
    order_id = await place(store_id, [(pid, oid, 1500)], phone=phone, name=name)
    await packed(client, headers, order_id, [1500])
    handed = await act(client, headers, order_id, "hand-over")
    assert handed.status_code == 200, handed.text
    paid = await act(
        client, headers, order_id, "pay", {"method": "cash", "amount_tendered_paise": 22500}
    )
    assert paid.status_code == 200, paid.text
    return order_id


async def test_unknown_customer_has_no_name_or_address() -> None:
    async with api() as c:
        _, h = await store(c)
        key = await create_bot_key(c, h)

        r = await c.get("/api/v1/bot/customers/+919811111111", headers=bot_headers(key))
        assert r.status_code == 200, r.text
        assert r.json() == {
            "phone": "+919811111111",
            "name": None,
            "last_delivery_address": None,
        }


async def test_phone_placeholder_name_reads_as_null_and_address_is_latest_delivery() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        phone = "+919811111112"

        await place(
            sid, [(pid, oid, 100)], phone=phone, name="", fulfilment="delivery", address="Flat 1"
        )
        await place(
            sid, [(pid, oid, 100)], phone=phone, name="", fulfilment="delivery", address="Flat 2"
        )

        r = await c.get(f"/api/v1/bot/customers/{phone}", headers=bot_headers(key))
        assert r.status_code == 200, r.text
        assert r.json()["name"] is None
        assert r.json()["last_delivery_address"] == "Flat 2"


async def test_phone_written_two_ways_is_one_customer() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        order_id = await place(sid, [(pid, oid, 1500)], phone="+919876543210")

        r = await c.get(
            "/api/v1/bot/customers/9876543210/orders?state=open",
            headers=bot_headers(key),
        )
        assert r.status_code == 200, r.text
        orders = r.json()["orders"]
        assert [o["id"] for o in orders] == [str(order_id)]


async def test_open_is_oldest_first_and_past_is_completed_newest_first() -> None:
    async with api() as c:
        sid, h = await store(c)
        key = await create_bot_key(c, h)
        phone = "+919811100005"

        completed_id = await complete_order(c, h, sid, phone=phone)

        pid, oid = await sugar(c, h)
        second = await place(sid, [(pid, oid, 1500)], phone=phone)
        third = await place(sid, [(pid, oid, 1500)], phone=phone)

        open_res = await c.get(
            f"/api/v1/bot/customers/{phone}/orders?state=open", headers=bot_headers(key)
        )
        past_res = await c.get(
            f"/api/v1/bot/customers/{phone}/orders?state=past", headers=bot_headers(key)
        )
        assert open_res.status_code == 200, open_res.text
        assert past_res.status_code == 200, past_res.text
        assert [o["id"] for o in open_res.json()["orders"]] == [str(second), str(third)]
        assert [o["id"] for o in past_res.json()["orders"]] == [str(completed_id)]


async def test_order_from_another_store_is_404() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        _, other_h = await store(c, uid="other-owner", phone="+919800000098")
        other_key = await create_bot_key(c, other_h)

        r = await c.get(f"/api/v1/bot/orders/{order_id}", headers=bot_headers(other_key))
        assert r.status_code == 404
        assert r.json()["error"]["code"] == "order_not_found"


async def test_unknown_state_is_422_invalid_status() -> None:
    async with api() as c:
        sid, h = await store(c)
        key = await create_bot_key(c, h)
        pid, oid = await sugar(c, h)
        await place(sid, [(pid, oid, 1500)])

        r = await c.get(
            "/api/v1/bot/customers/+919811100001/orders?state=all",
            headers=bot_headers(key),
        )
        assert r.status_code == 422
        assert r.json()["error"]["code"] == "invalid_status"


async def test_order_detail_carries_lines_and_bill_total() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await packed(c, h, order_id, [1500])

        r = await c.get(f"/api/v1/bot/orders/{order_id}", headers=bot_headers(key))
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["number"] == order["number"]
        assert body["bill_total_paise"] == 22500
        line = body["lines"][0]
        assert line["product_id"] == str(pid)
        assert line["selling_option_id"] == str(oid)
        assert line["base_quantity"] == 1500
        assert line["packed_base_quantity"] == 1500
