"""Order reads need orders.read."""

import pytest
from httpx import AsyncClient

from tests.orders_flow import api, error_code, get_order, place, store, sugar
from tests.orders_helpers import register_member

pytestmark = pytest.mark.asyncio


async def _store_with_order(c: AsyncClient) -> tuple[str, dict[str, str], str]:
    sid, owner = await store(c)
    pid, oid = await sugar(c, owner)
    order_id = await place(sid, [(pid, oid, 1000)])
    return sid, owner, str(order_id)


async def test_inventory_role_cannot_list_or_read_orders() -> None:
    async with api() as c:
        _, owner, order_id = await _store_with_order(c)
        h = await register_member(
            c, owner_headers=owner, uid="inv-user", phone="+919800000101", role="inventory"
        )

        listed = await c.get("/api/v1/orders", headers=h)
        assert listed.status_code == 403, listed.text
        assert error_code(listed) == "permission_denied"
        detail = await get_order(c, h, order_id)  # type: ignore[arg-type]
        assert detail.status_code == 403, detail.text


async def test_cashier_can_list_and_read_orders() -> None:
    async with api() as c:
        _, owner, order_id = await _store_with_order(c)
        h = await register_member(
            c, owner_headers=owner, uid="cash-user", phone="+919800000102", role="cashier"
        )

        listed = await c.get("/api/v1/orders", headers=h)
        assert listed.status_code == 200, listed.text
        assert len(listed.json()["items"]) == 1
        detail = await get_order(c, h, order_id)  # type: ignore[arg-type]
        assert detail.status_code == 200, detail.text


async def test_owner_can_list_orders() -> None:
    async with api() as c:
        _, owner, _ = await _store_with_order(c)
        listed = await c.get("/api/v1/orders", headers=owner)
        assert listed.status_code == 200, listed.text
