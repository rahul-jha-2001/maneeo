from tests.bot_flow import bot_headers, create_bot_key
from tests.orders_flow import (
    accepted,
    act,
    api,
    get_order,
    packed,
    place,
    store,
    sugar,
)


async def outbox(client, key: str) -> list[dict]:
    r = await client.get("/api/v1/bot/outbox", headers=bot_headers(key))
    assert r.status_code == 200, r.text
    events: list[dict] = r.json()["events"]
    return events


async def test_placing_writes_no_event_but_accept_does() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        order_id = await place(sid, [(pid, oid, 1500)])
        assert await outbox(c, key) == []

        await accepted(c, h, order_id)
        events = await outbox(c, key)
        assert len(events) == 1
        event = events[0]
        assert event["order_id"] == str(order_id)
        assert event["kind"] == "order_status"
        assert event["payload"]["event"]["to_status"] == "accepted"
        assert event["payload"]["order"]["number"] == 1


async def test_events_follow_the_lifecycle_in_order() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        order_id = await place(sid, [(pid, oid, 1500)], fulfilment="delivery", address="12 MG Road")
        await packed(c, h, order_id, [1500])
        assert (await act(c, h, order_id, "hand-over")).status_code == 200
        paid = await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 22500})
        assert paid.status_code == 200, paid.text

        events = await outbox(c, key)
        assert [e["payload"]["event"]["to_status"] for e in events] == [
            "accepted",
            "packed",
            "out_for_delivery",
            "completed",
        ]
        packed_event = next(e for e in events if e["payload"]["event"]["to_status"] == "packed")
        assert packed_event["payload"]["order"]["bill_total_paise"] == 22500


async def test_returned_event_carries_the_lines() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        order_id = await place(sid, [(pid, oid, 1500)])
        await packed(c, h, order_id, [1500])
        returned = await act(c, h, order_id, "return", {"remark": "damaged"})
        assert returned.status_code == 200, returned.text

        events = await outbox(c, key)
        last = events[-1]["payload"]
        assert last["event"]["to_status"] == "returned"
        line = last["order"]["lines"][0]
        assert line["product_id"] == str(pid)
        assert line["selling_option_id"] == str(oid)
        assert line["base_quantity"] == 1500


async def test_ack_hides_events_and_is_idempotent() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)

        event_id = (await outbox(c, key))[0]["id"]
        ack = await c.post(
            "/api/v1/bot/outbox/ack",
            headers=bot_headers(key),
            json={"ids": [event_id]},
        )
        assert ack.status_code == 200, ack.text
        assert ack.json() == {"acked": 1}
        assert await outbox(c, key) == []

        again = await c.post(
            "/api/v1/bot/outbox/ack",
            headers=bot_headers(key),
            json={"ids": [event_id]},
        )
        assert again.json() == {"acked": 0}


async def test_ack_ignores_other_stores_ids() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)
        event_id = (await outbox(c, key))[0]["id"]

        _, other_h = await store(c, uid="other-owner", phone="+919800000098")
        other_key = await create_bot_key(c, other_h)
        ack = await c.post(
            "/api/v1/bot/outbox/ack",
            headers=bot_headers(other_key),
            json={"ids": [event_id]},
        )
        assert ack.json() == {"acked": 0}
        assert [e["id"] for e in await outbox(c, key)] == [event_id]


async def test_failed_action_writes_no_event() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])

        stale = await act(c, h, order_id, "accept", version="999")
        assert stale.status_code == 409
        assert await outbox(c, key) == []
        # The order is untouched.
        assert (await get_order(c, h, order_id)).json()["status"] == "placed"
