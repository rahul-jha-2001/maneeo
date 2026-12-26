from sqlalchemy import text

from src.shared.database import async_session_factory
from tests.bot.retail.helpers import local_retail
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


async def test_placing_writes_no_event_but_accept_does() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        retail = local_retail(sid)

        order_id = await place(sid, [(pid, oid, 1500)])
        assert await retail.outbox() == []

        await accepted(c, h, order_id)
        events = await retail.outbox()
        assert len(events) == 1
        event = events[0]
        assert event.order_id == order_id
        assert event.kind == "order_status"
        assert event.payload["event"]["to_status"] == "accepted"
        assert event.payload["order"]["number"] == 1


async def test_events_follow_the_lifecycle_in_order() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        retail = local_retail(sid)

        order_id = await place(sid, [(pid, oid, 1500)], fulfilment="delivery", address="12 MG Road")
        await packed(c, h, order_id, [1500])
        assert (await act(c, h, order_id, "hand-over")).status_code == 200
        paid = await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 22500})
        assert paid.status_code == 200, paid.text

        events = await retail.outbox()
        assert [e.payload["event"]["to_status"] for e in events] == [
            "accepted",
            "packed",
            "out_for_delivery",
            "completed",
        ]
        packed_event = next(e for e in events if e.payload["event"]["to_status"] == "packed")
        assert packed_event.payload["order"]["bill_total_paise"] == 22500


async def test_returned_event_carries_the_lines() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        retail = local_retail(sid)

        order_id = await place(sid, [(pid, oid, 1500)])
        await packed(c, h, order_id, [1500])
        returned = await act(c, h, order_id, "return", {"remark": "damaged"})
        assert returned.status_code == 200, returned.text

        events = await retail.outbox()
        last = events[-1].payload
        assert last["event"]["to_status"] == "returned"
        line = last["order"]["lines"][0]
        assert line["product_id"] == str(pid)
        assert line["selling_option_id"] == str(oid)
        assert line["base_quantity"] == 1500


async def test_ack_hides_events_and_is_idempotent() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        retail = local_retail(sid)
        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)

        event_id = (await retail.outbox())[0].id
        assert await retail.ack([event_id]) == 1
        assert await retail.outbox() == []
        assert await retail.ack([event_id]) == 0


async def test_ack_ignores_other_stores_ids() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        retail = local_retail(sid)
        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)
        event_id = (await retail.outbox())[0].id

        other_sid, _ = await store(c, uid="other-owner", phone="+919800000098")
        assert await local_retail(other_sid).ack([event_id]) == 0
        assert [event.id for event in await retail.outbox()] == [event_id]


async def test_failed_action_writes_no_event() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        retail = local_retail(sid)
        order_id = await place(sid, [(pid, oid, 1500)])

        stale = await act(c, h, order_id, "accept", version="999")
        assert stale.status_code == 409
        assert await retail.outbox() == []
        # The order is untouched.
        assert (await get_order(c, h, order_id)).json()["status"] == "placed"


async def test_outbox_pending_index_is_partial() -> None:
    async with async_session_factory() as db:
        definition = await db.scalar(
            text("select indexdef from pg_indexes where indexname = 'ix_bot_outbox_pending'")
        )
    assert definition is not None
    assert "WHERE (delivered_at IS NULL)" in definition
