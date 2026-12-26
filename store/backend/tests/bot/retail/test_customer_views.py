import uuid
from typing import Literal, cast

import pytest
from httpx import AsyncClient

from src.bot.retail.port import RetailRefused
from tests.bot.retail.helpers import local_retail
from tests.orders_flow import (
    act,
    api,
    packed,
    place,
    store,
    sugar,
)


async def complete_order(
    client: AsyncClient,
    headers: dict[str, str],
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
        sid, _ = await store(c)
    phone = "+919811111111"
    customer = await local_retail(sid).customer(phone)
    assert customer.phone == phone
    assert customer.name is None
    assert customer.last_delivery_address is None


async def test_phone_placeholder_name_reads_as_null_and_address_is_latest_delivery() -> None:
    async with api() as c:
        sid, headers = await store(c)
        product, option = await sugar(c, headers)
        phone = "+919811111112"
        for address in ("Flat 1", "Flat 2"):
            await place(
                sid,
                [(product, option, 100)],
                phone=phone,
                name="",
                fulfilment="delivery",
                address=address,
            )
    customer = await local_retail(sid).customer(phone)
    assert customer.name is None
    assert customer.last_delivery_address == "Flat 2"


async def test_phone_written_two_ways_is_one_customer() -> None:
    async with api() as c:
        sid, headers = await store(c)
        product, option = await sugar(c, headers)
        order = await place(sid, [(product, option, 1500)], phone="+919876543210")
    orders = await local_retail(sid).customer_orders("9876543210", "open")
    assert [item.id for item in orders] == [order]


async def test_open_is_oldest_first_and_past_is_completed_newest_first() -> None:
    async with api() as c:
        sid, headers = await store(c)
        phone = "+919811100005"
        first = await complete_order(c, headers, sid, phone=phone)
        second = await complete_order(c, headers, sid, phone=phone)
        product, option = await sugar(c, headers)
        third = await place(sid, [(product, option, 1500)], phone=phone)
        fourth = await place(sid, [(product, option, 1500)], phone=phone)
    retail = local_retail(sid)
    assert [order.id for order in await retail.customer_orders(phone, "open")] == [third, fourth]
    assert [order.id for order in await retail.customer_orders(phone, "past")] == [second, first]


async def test_orders_from_another_store_are_excluded() -> None:
    async with api() as c:
        sid, headers = await store(c)
        product, option = await sugar(c, headers)
        await place(sid, [(product, option, 1500)])
        other_sid, _ = await store(c, uid="other-owner", phone="+919800000098")
    assert await local_retail(other_sid).customer_orders("+919811100001", "open") == []


async def test_unknown_state_is_refused() -> None:
    async with api() as c:
        sid, _ = await store(c)
    # The port type rejects this state statically; exercise the runtime guard as well.
    with pytest.raises(RetailRefused) as error:
        await local_retail(sid).customer_orders(
            "+919811100001", cast(Literal["open", "past"], "all")
        )
    assert error.value.code == "invalid_status"


async def test_order_view_carries_lines_and_bill_total() -> None:
    async with api() as c:
        sid, headers = await store(c)
        product, option = await sugar(c, headers)
        order_id = await place(sid, [(product, option, 1500)])
        packed_order = await packed(c, headers, order_id, [1500])
    (order,) = await local_retail(sid).customer_orders("+919811100001", "open")
    assert order.id == order_id
    assert order.number == packed_order["number"]
    assert order.bill_total_paise == 22500
    (line,) = order.lines
    assert line.product_id == product
    assert line.selling_option_id == option
    assert line.base_quantity == 1500
    assert line.packed_base_quantity == 1500
