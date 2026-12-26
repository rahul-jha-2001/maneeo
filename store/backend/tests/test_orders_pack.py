"""Pack an accepted order into a bill (orders plan Task 5, fixes plan Task 4)."""

import asyncio
import uuid

import pytest
from sqlalchemy import text

from src.shared.database import async_session_factory
from tests.orders_flow import (
    accepted,
    act,
    api,
    committed,
    deactivate,
    error_code,
    get_bill,
    get_order,
    ledger,
    pack_body,
    place,
    rice_pack,
    set_option_price,
    set_stock,
    stock_of,
    stock_revision,
    store,
    sugar,
)
from tests.orders_helpers import register_member

pytestmark = pytest.mark.asyncio


async def test_pack_creates_awaiting_payment_bill_from_packed_amounts_and_deducts_once() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)

        r = await act(c, h, order_id, "pack", pack_body(order, [1520]))

        assert r.status_code == 200, r.text
        body = r.json()
        assert body["status"] == "packed" and body["bill_total_paise"] == 22800
        assert body["lines"][0]["packed_base_quantity"] == 1520
        assert body["lines"][0]["confirmed_by"] == "scan"
        bill = await get_bill(c, h, body["bill_id"])
        assert bill["status"] == "awaiting_payment"
        assert [ln["base_quantity"] for ln in bill["lines"]] == [1520]
        assert bill["total_paise"] == 22800
        assert await stock_of(pid) == 100000 - 1520
        assert await ledger(pid, "sale") == [("sale", -1520)]
        assert await committed(sid) == {}


async def test_pack_bumps_the_stock_revision() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        before = await stock_revision(c, h)

        assert (await act(c, h, order_id, "pack", pack_body(order, [1500]))).status_code == 200

        assert await stock_revision(c, h) == before + 1


async def test_pack_uses_the_order_price_not_the_current_price() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        await set_option_price(oid, 20000)

        r = await act(c, h, order_id, "pack", pack_body(order, [1500]))

        assert r.status_code == 200, r.text
        bill = await get_bill(c, h, r.json()["bill_id"])
        assert bill["lines"][0]["unit_price_paise"] == 15000
        assert bill["total_paise"] == 22500


async def test_unavailable_line_is_left_off_the_bill_and_stores_zero() -> None:
    async with api() as c:
        sid, h = await store(c)
        a = await sugar(c, h, name="Sugar")
        b = await sugar(c, h, name="Dal")
        order_id = await place(sid, [(a[0], a[1], 1000), (b[0], b[1], 1000)])
        order = await accepted(c, h, order_id)

        r = await act(c, h, order_id, "pack", pack_body(order, [1000, 0]))

        assert r.status_code == 200, r.text
        lines = {ln["product_name"]: ln for ln in r.json()["lines"]}
        assert lines["Dal"]["packed_base_quantity"] == 0 and lines["Dal"]["confirmed_by"] is None
        bill = await get_bill(c, h, r.json()["bill_id"])
        assert [ln["product_name"] for ln in bill["lines"]] == ["Sugar"]
        assert await stock_of(b[0]) == 100000


async def test_nothing_packed_is_refused() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)

        r = await act(c, h, order_id, "pack", pack_body(order, [0]))

        assert r.status_code == 409 and error_code(r) == "nothing_packed"
        after = (await get_order(c, h, order_id)).json()
        assert after["status"] == "accepted" and after["bill_id"] is None


@pytest.mark.parametrize(("packed", "reason"), [(3000, "over_ordered"), (1500, "not_whole_packs")])
async def test_fixed_pack_over_ordered_or_partial_is_rejected(packed: int, reason: str) -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await rice_pack(c, h)
        order_id = await place(sid, [(pid, oid, 2000)])
        order = await accepted(c, h, order_id)

        r = await act(c, h, order_id, "pack", pack_body(order, [packed]))

        assert r.status_code == 422 and error_code(r) == "invalid_packed_quantity"
        assert r.json()["error"]["details"]["reason"] == reason
        assert await stock_of(pid) == 100000


async def test_fixed_pack_can_be_packed_short_in_whole_packs() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await rice_pack(c, h)
        order_id = await place(sid, [(pid, oid, 2000)])
        order = await accepted(c, h, order_id)

        r = await act(c, h, order_id, "pack", pack_body(order, [1000]))

        assert r.status_code == 200, r.text
        assert r.json()["bill_total_paise"] == 9000


async def test_loose_extra_must_come_from_available_stock() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h, stock=2000)
        mine = await place(sid, [(pid, oid, 1500)])
        other = await place(sid, [(pid, oid, 400)])
        order = await accepted(c, h, mine)
        await accepted(c, h, other)  # available is now 2000 - 1500 - 400 = 100

        too_much = await act(c, h, mine, "pack", pack_body(order, [1700]))  # extra 200 > 100
        assert too_much.status_code == 422 and error_code(too_much) == "invalid_packed_quantity"
        assert too_much.json()["error"]["details"]["reason"] == "over_available"

        ok = await act(c, h, mine, "pack", pack_body(order, [1600]))  # extra 100 <= 100
        assert ok.status_code == 200, ok.text
        assert await stock_of(pid) == 400


async def test_packed_line_needs_a_confirmation_method() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)

        r = await act(c, h, order_id, "pack", pack_body(order, [1500], by=None))

        assert r.status_code == 422
        assert await stock_of(pid) == 100000


async def test_real_stock_short_is_reported_and_nothing_changes() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        await set_stock(pid, 1000)  # the shelf count was wrong

        r = await act(c, h, order_id, "pack", pack_body(order, [1500]))

        assert r.status_code == 409 and error_code(r) == "insufficient_stock"
        after = (await get_order(c, h, order_id)).json()
        assert after["status"] == "accepted" and after["bill_id"] is None
        assert await stock_of(pid) == 1000
        assert await ledger(pid, "sale") == []
        listing = await c.get("/api/v1/bills?status=awaiting_payment", headers=h)
        assert listing.json()["items"] == []


async def test_pack_lines_must_match_the_order_exactly() -> None:
    async with api() as c:
        sid, h = await store(c)
        a = await sugar(c, h, name="Sugar")
        b = await sugar(c, h, name="Dal")
        order_id = await place(sid, [(a[0], a[1], 1000), (b[0], b[1], 1000)])
        order = await accepted(c, h, order_id)
        other_id = await place(sid, [(a[0], a[1], 500)])
        foreign = (await get_order(c, h, other_id)).json()["lines"][0]["id"]
        full = pack_body(order, [1000, 1000])["lines"]

        bodies = {
            "missing": {"lines": full[:1]},
            "repeated": {"lines": [full[0], full[0]]},
            "foreign": {"lines": [full[0], {**full[1], "order_line_id": foreign}]},
        }
        for name, body in bodies.items():
            r = await act(c, h, order_id, "pack", body)
            assert r.status_code == 422, name
            assert error_code(r) == "invalid_pack_lines", name

        assert await stock_of(a[0]) == 100000 and await stock_of(b[0]) == 100000


async def test_second_pack_with_new_key_does_not_deduct_again() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        assert (await act(c, h, order_id, "pack", pack_body(order, [1500]))).status_code == 200

        again = await act(c, h, order_id, "pack", pack_body(order, [1500]))

        assert again.status_code == 409 and error_code(again) == "order_invalid_transition"
        assert await ledger(pid, "sale") == [("sale", -1500)]
        assert await stock_of(pid) == 98500


async def test_same_key_pack_replays_without_deducting_again() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')
        key = str(uuid.uuid4())
        body = pack_body(order, [1500])

        first = await act(c, h, order_id, "pack", body, key=key, version=version)
        second = await act(c, h, order_id, "pack", body, key=key, version=version)

        assert first.status_code == 200 and second.status_code == 200
        assert second.json() == first.json()
        assert await ledger(pid, "sale") == [("sale", -1500)]


async def test_pack_works_for_a_product_deactivated_after_placing() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        await deactivate(pid)

        r = await act(c, h, order_id, "pack", pack_body(order, [1500]))

        assert r.status_code == 200, r.text


async def test_pack_before_accept_is_an_invalid_transition() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = (await get_order(c, h, order_id)).json()

        r = await act(c, h, order_id, "pack", pack_body(order, [1500]))

        assert r.status_code == 409 and error_code(r) == "order_invalid_transition"
        assert await stock_of(pid) == 100000


async def test_cashier_can_pack_and_inventory_role_cannot() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        inventory = await register_member(
            c, owner_headers=h, uid="inv-2", phone="+919800000203", role="inventory"
        )
        cashier = await register_member(
            c, owner_headers=h, uid="cash-2", phone="+919800000204", role="cashier"
        )
        version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')

        denied = await act(
            c, inventory, order_id, "pack", pack_body(order, [1500]), version=version
        )
        allowed = await act(c, cashier, order_id, "pack", pack_body(order, [1500]))

        assert denied.status_code == 403
        assert allowed.status_code == 200, allowed.text


async def test_pack_waits_for_a_counter_lock_and_finishes_without_deadlock() -> None:
    """A counter checkout locks products in ascending id order. Pack must never hold a
    higher product while waiting for a lower one, or the two deadlock."""
    async with api() as c:
        sid, h = await store(c)
        first = await sugar(c, h, name="Sugar")
        second = await sugar(c, h, name="Dal")
        lo, hi = sorted([first, second], key=lambda p: p[0])
        order_id = await place(sid, [(lo[0], lo[1], 1000), (hi[0], hi[1], 1000)])
        order = await accepted(c, h, order_id)
        packed = {lo[0]: 1000, hi[0]: 1100}  # the higher product has a loose extra
        quantities = [packed[uuid.UUID(ln["product_id"])] for ln in order["lines"]]

        async with async_session_factory() as counter:
            await counter.execute(text("SET LOCAL lock_timeout = '3s'"))
            await counter.execute(
                text("SELECT id FROM products WHERE id = :p FOR UPDATE"), {"p": lo[0]}
            )
            pack = asyncio.create_task(act(c, h, order_id, "pack", pack_body(order, quantities)))
            await asyncio.sleep(0.5)  # pack is now waiting for the lower product
            # Must not fail: pack may not be holding the higher product.
            await counter.execute(
                text("SELECT id FROM products WHERE id = :p FOR UPDATE"), {"p": hi[0]}
            )
            await counter.rollback()

        r = await asyncio.wait_for(pack, timeout=10)
        assert r.status_code == 200, r.text


async def test_same_key_retry_after_short_stock_succeeds_once_stock_is_fixed() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')
        key = str(uuid.uuid4())
        body = pack_body(order, [1500])
        await set_stock(pid, 1000)

        short = await act(c, h, order_id, "pack", body, key=key, version=version)
        assert short.status_code == 409 and error_code(short) == "insufficient_stock"
        line = (await get_order(c, h, order_id)).json()["lines"][0]
        assert line["packed_base_quantity"] is None and line["confirmed_by"] is None

        await set_stock(pid, 5000)
        retry = await act(c, h, order_id, "pack", body, key=key, version=version)
        replay = await act(c, h, order_id, "pack", body, key=key, version=version)

        assert retry.status_code == 200, retry.text
        assert retry.json()["bill_total_paise"] == 22500 and retry.json()["version"] == 3
        assert replay.json() == retry.json()
        assert await ledger(pid, "sale") == [("sale", -1500)]


async def test_pack_rejects_short_stock_even_when_store_policy_is_allow() -> None:
    async with api() as c:
        sid, h = await store(c)
        policy_res = await c.put(
            "/api/v1/stores/current/stock-policy",
            headers={**h, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "allow"},
        )
        assert policy_res.status_code == 200, policy_res.text

        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        await set_stock(pid, 1000)

        r = await act(c, h, order_id, "pack", pack_body(order, [1500]))

        assert r.status_code == 409 and error_code(r) == "insufficient_stock"
        after = (await get_order(c, h, order_id)).json()
        assert after["status"] == "accepted" and after["bill_id"] is None
        assert await stock_of(pid) == 1000
        assert await ledger(pid, "sale") == []
