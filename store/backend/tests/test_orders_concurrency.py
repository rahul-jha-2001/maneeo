"""Order actions running at the same time as counter checkouts (orders plan Task 7)."""

import asyncio
import uuid

import pytest
from httpx import AsyncClient, Response

from tests.orders_flow import (
    accepted,
    act,
    api,
    get_order,
    ledger,
    pack_body,
    place,
    stock_of,
    store,
    sugar,
)

pytestmark = pytest.mark.asyncio


async def _counter_bill(
    c: AsyncClient, h: dict[str, str], lines: list[tuple[uuid.UUID, int]]
) -> tuple[str, str]:
    """A counter draft with the given (selling_option_id, base_quantity) lines, in that order."""
    r = await c.post("/api/v1/bills", headers={**h, "Idempotency-Key": str(uuid.uuid4())})
    assert r.status_code == 201, r.text
    bill_id, version = r.json()["id"], r.headers["ETag"].strip('"')
    for option_id, quantity in lines:
        r = await c.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**h, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": str(option_id), "base_quantity": quantity},
        )
        assert r.status_code in (200, 201), r.text
        version = r.headers["ETag"].strip('"')
    return bill_id, version


async def _checkout(h: dict[str, str], bill_id: str, version: str) -> Response:
    async with api() as c:
        return await c.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**h, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 10_000_000},
        )


async def _order_action(
    h: dict[str, str], order_id: uuid.UUID, name: str, body: dict[str, object] | None, version: str
) -> Response:
    async with api() as c:
        return await act(c, h, order_id, name, body, version=version)


async def test_counter_checkout_and_order_accept_on_two_products_both_finish() -> None:
    async with api() as c:
        sid, h = await store(c)
        a = await sugar(c, h, name="Sugar")
        b = await sugar(c, h, name="Dal")
        bill_id, bill_version = await _counter_bill(c, h, [(b[1], 500), (a[1], 500)])
        order_id = await place(sid, [(a[0], a[1], 1000), (b[0], b[1], 1000)])
        order_version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')

    counter, accept = await asyncio.wait_for(
        asyncio.gather(
            _checkout(h, bill_id, bill_version),
            _order_action(h, order_id, "accept", None, order_version),
        ),
        timeout=20,
    )

    assert counter.status_code == 200, counter.text
    assert accept.status_code == 200, accept.text


async def test_counter_checkout_and_pack_never_oversell() -> None:
    async with api() as c:
        sid, h = await store(c)
        policy_res = await c.put(
            "/api/v1/stores/current/stock-policy",
            headers={**h, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "block"},
        )
        assert policy_res.status_code == 200, policy_res.text
        pid, oid = await sugar(c, h, stock=1000)
        bill_id, bill_version = await _counter_bill(c, h, [(oid, 800)])
        order_id = await place(sid, [(pid, oid, 800)])
        order = await accepted(c, h, order_id)
        order_version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')

    counter, pack = await asyncio.wait_for(
        asyncio.gather(
            _checkout(h, bill_id, bill_version),
            _order_action(h, order_id, "pack", pack_body(order, [800]), order_version),
        ),
        timeout=20,
    )

    assert sorted([counter.status_code, pack.status_code]) == [200, 409], (counter.text, pack.text)
    loser = counter if counter.status_code == 409 else pack
    assert loser.json()["error"]["code"] == "insufficient_stock"
    assert await stock_of(pid) == 200


async def test_two_packs_of_the_same_order_at_once_deduct_once() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')
        body = pack_body(order, [1500])

    first, second = await asyncio.wait_for(
        asyncio.gather(
            _order_action(h, order_id, "pack", body, version),
            _order_action(h, order_id, "pack", body, version),
        ),
        timeout=20,
    )

    assert sorted([first.status_code, second.status_code]) == [200, 409], (first.text, second.text)
    assert await ledger(pid, "sale") == [("sale", -1500)]
    assert await stock_of(pid) == 98500
