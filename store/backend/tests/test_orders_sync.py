"""Committed stock in the stock snapshot (orders plan Task 7)."""

import pytest

from tests.orders_flow import act, api, pack_body, place, stock_item, store, sugar

pytestmark = pytest.mark.asyncio


async def test_stock_snapshot_shows_committed_for_accepted_orders_only() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])

        assert (await stock_item(c, h, pid))["committed_base_quantity"] == 0  # placed

        accept = await act(c, h, order_id, "accept")
        assert accept.status_code == 200, accept.text
        assert (await stock_item(c, h, pid))["committed_base_quantity"] == 1500

        pack = await act(c, h, order_id, "pack", pack_body(accept.json(), [1500]))
        assert pack.status_code == 200, pack.text
        item = await stock_item(c, h, pid)
        assert item["committed_base_quantity"] == 0
        assert item["stock_base_quantity"] == 98500


async def test_committed_adds_up_across_orders_and_drops_on_cancel() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        first = await place(sid, [(pid, oid, 1500)])
        second = await place(sid, [(pid, oid, 700)])
        assert (await act(c, h, first, "accept")).status_code == 200
        assert (await act(c, h, second, "accept")).status_code == 200
        assert (await stock_item(c, h, pid))["committed_base_quantity"] == 2200

        assert (
            await act(c, h, first, "cancel", {"remark": "Customer ne cancel kiya"})
        ).status_code == 200

        assert (await stock_item(c, h, pid))["committed_base_quantity"] == 700


async def test_products_without_orders_report_zero_committed() -> None:
    async with api() as c:
        _, h = await store(c)
        pid, _ = await sugar(c, h)

        assert (await stock_item(c, h, pid))["committed_base_quantity"] == 0
