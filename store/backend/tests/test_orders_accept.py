"""Accept, decline and cancel (orders plan Task 4)."""

import uuid

import pytest

from tests.orders_flow import (
    act,
    api,
    committed,
    error_code,
    get_order,
    place,
    stock_item,
    stock_revision,
    store,
    sugar,
)
from tests.orders_helpers import register_member

pytestmark = pytest.mark.asyncio


async def test_accept_commits_stock_and_bumps_stock_revision() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        before = await stock_revision(c, h)

        r = await act(c, h, order_id, "accept")

        assert r.status_code == 200, r.text
        body = r.json()
        assert body["status"] == "accepted" and body["shortages"] == []
        assert await stock_revision(c, h) == before + 1
        assert (await stock_item(c, h, pid))["stock_base_quantity"] == 100000  # nothing deducted
        assert await committed(sid) == {pid: 1500}


async def test_accept_short_order_is_allowed_and_reports_the_shortage() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h, stock=1000)
        order_id = await place(sid, [(pid, oid, 1500)])

        r = await act(c, h, order_id, "accept")

        assert r.status_code == 200, r.text
        assert r.json()["status"] == "accepted"
        assert r.json()["shortages"] == [
            {"product_id": str(pid), "product_name": "Sugar", "required": 1500, "available": 1000}
        ]


async def test_shortage_counts_stock_committed_to_other_orders() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h, stock=2000)
        first = await place(sid, [(pid, oid, 1500)])
        second = await place(sid, [(pid, oid, 1000)])
        assert (await act(c, h, first, "accept")).status_code == 200

        r = await act(c, h, second, "accept")

        assert r.json()["shortages"] == [
            {"product_id": str(pid), "product_name": "Sugar", "required": 1000, "available": 500}
        ]


async def test_detail_shows_available_stock_per_line_before_accepting() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h, stock=2000)
        first = await place(sid, [(pid, oid, 1500)])
        second = await place(sid, [(pid, oid, 1000)])
        assert (await act(c, h, first, "accept")).status_code == 200

        line = (await c.get(f"/api/v1/orders/{second}", headers=h)).json()["lines"][0]

        assert line["available_base_quantity"] == 500


async def test_decline_needs_a_remark_and_keeps_it() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])

        blank = await act(c, h, order_id, "decline", {"remark": "   "})
        assert blank.status_code == 422

        r = await act(c, h, order_id, "decline", {"remark": "  Stock khatam  "})

        assert r.status_code == 200, r.text
        assert r.json()["status"] == "declined"
        assert r.json()["status_reason"] == "Stock khatam"
        assert r.json()["events"][-1]["remark"] == "Stock khatam"


async def test_cancel_from_accepted_releases_committed_and_bumps_revision() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        assert (await act(c, h, order_id, "accept")).status_code == 200
        before = await stock_revision(c, h)

        r = await act(c, h, order_id, "cancel", {"remark": "Customer ne mana kiya"})

        assert r.status_code == 200, r.text
        assert r.json()["status"] == "cancelled"
        assert await committed(sid) == {}
        assert await stock_revision(c, h) == before + 1


async def test_cancel_from_placed_leaves_the_stock_revision_alone() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        before = await stock_revision(c, h)

        r = await act(c, h, order_id, "cancel", {"remark": "Galti se"})

        assert r.status_code == 200, r.text
        assert await stock_revision(c, h) == before


async def test_accept_twice_is_an_invalid_transition() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        assert (await act(c, h, order_id, "accept")).status_code == 200

        r = await act(c, h, order_id, "accept")

        assert r.status_code == 409
        assert error_code(r) == "order_invalid_transition"
        assert r.json()["error"]["details"] == {"status": "accepted", "action": "accept"}
        assert await committed(sid) == {pid: 1500}  # not counted twice


async def test_decline_after_accept_is_an_invalid_transition() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        assert (await act(c, h, order_id, "accept")).status_code == 200

        r = await act(c, h, order_id, "decline", {"remark": "late"})

        assert r.status_code == 409 and error_code(r) == "order_invalid_transition"


async def test_cashier_can_accept_and_inventory_role_cannot() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        inventory = await register_member(
            c, owner_headers=h, uid="inv-1", phone="+919800000201", role="inventory"
        )
        cashier = await register_member(
            c, owner_headers=h, uid="cash-1", phone="+919800000202", role="cashier"
        )

        denied = await act(c, inventory, order_id, "accept", version="1")
        allowed = await act(c, cashier, order_id, "accept")

        assert denied.status_code == 403
        assert allowed.status_code == 200, allowed.text


async def test_accept_replay_returns_the_same_body_with_its_shortages() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h, stock=1000)
        order_id = await place(sid, [(pid, oid, 1500)])
        version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')
        key = str(uuid.uuid4())

        first = await act(c, h, order_id, "accept", key=key, version=version)
        again = await act(c, h, order_id, "accept", key=key, version=version)

        assert first.status_code == 200 and again.status_code == 200
        assert again.json() == first.json()
        assert again.json()["shortages"][0]["available"] == 1000
        assert again.headers["ETag"] == first.headers["ETag"] == '"2"'
