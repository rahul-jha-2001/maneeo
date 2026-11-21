import asyncio
import uuid

import pytest
from sqlalchemy import event
from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import async_sessionmaker

from src.bot.retail.local import LocalRetailAdapter
from src.bot.retail.port import OrderTotalChanged, RetailRefused, RetailUnavailable
from src.bot.retail.schemas import BotPlaceOrderRequest
from src.devices.push import PushSender
from src.shared.database import async_session_factory
from tests.bot.retail.helpers import place_body
from tests.conftest import FakePushSender
from tests.orders_flow import act, api, deactivate, store, sugar


def adapter(store_id: str) -> LocalRetailAdapter:
    return LocalRetailAdapter(uuid.UUID(store_id), async_session_factory, FakePushSender())


def payload(product: uuid.UUID, option: uuid.UUID, *, total: int = 22500) -> BotPlaceOrderRequest:
    return BotPlaceOrderRequest.model_validate(
        place_body(product, option, expected_total_paise=total)
    )


async def test_catalogue_cached_until_revision_moves() -> None:
    async with api() as client:
        store_id, headers = await store(client)
        product, option = await sugar(client, headers)
        local = adapter(store_id)
        first = await local.catalogue()
        assert await local.catalogue() is first
        order = await local.place_order(payload(product, option), uuid.uuid4())
        response = await act(client, headers, order.id, "accept")
        assert response.status_code == 200, response.text

    second = await local.catalogue()
    assert second is not first
    assert second.stock_revision > first.stock_revision
    assert second.products[0].available_base_quantity == 98500


async def test_place_order_once_and_replay_pushes_once(monkeypatch: pytest.MonkeyPatch) -> None:
    pushed: list[uuid.UUID] = []

    async def notify(order_id: uuid.UUID, sender: PushSender) -> None:
        pushed.append(order_id)

    monkeypatch.setattr("src.bot.retail.local.notify_new_order", notify)
    async with api() as client:
        store_id, headers = await store(client)
        product, option = await sugar(client, headers)
    local = adapter(store_id)
    key = uuid.uuid4()
    first = await local.place_order(payload(product, option), key)
    replay = await local.place_order(payload(product, option), key)
    assert replay == first
    await asyncio.gather(*local._tasks)
    assert pushed == [first.id]


async def test_total_changed_maps_and_key_reusable() -> None:
    async with api() as client:
        store_id, headers = await store(client)
        product, option = await sugar(client, headers)
    local = adapter(store_id)
    key = uuid.uuid4()
    with pytest.raises(OrderTotalChanged) as error:
        await local.place_order(payload(product, option, total=1), key)
    assert error.value.total_paise == 22500
    assert error.value.lines[0]["line_total_paise"] == 22500
    assert (await local.place_order(payload(product, option), key)).number == 1


async def test_refusal_maps_to_retail_refused() -> None:
    async with api() as client:
        store_id, headers = await store(client)
        product, option = await sugar(client, headers)
    await deactivate(product)
    with pytest.raises(RetailRefused) as error:
        await adapter(store_id).place_order(payload(product, option), uuid.uuid4())
    assert error.value.code == "product_inactive"


async def test_customer_and_orders_scoped_to_store() -> None:
    async with api() as client:
        first_id, headers = await store(client)
        other_id, _ = await store(client, uid="other-owner", phone="+919800000098")
        product, option = await sugar(client, headers)
    first, other = adapter(first_id), adapter(other_id)
    request = payload(product, option)
    order = await first.place_order(request, uuid.uuid4())
    assert [item.id for item in await first.customer_orders(request.customer_phone, "open")] == [
        order.id
    ]
    assert await other.customer_orders(request.customer_phone, "open") == []
    assert (await first.customer(request.customer_phone)).name == "Asha"
    assert (await other.customer(request.customer_phone)).name is None


async def test_outbox_and_ack() -> None:
    async with api() as client:
        first_id, headers = await store(client)
        other_id, _ = await store(client, uid="other-owner", phone="+919800000098")
        product, option = await sugar(client, headers)
        first, other = adapter(first_id), adapter(other_id)
        order = await first.place_order(payload(product, option), uuid.uuid4())
        response = await act(client, headers, order.id, "accept")
        assert response.status_code == 200, response.text

    (item,) = await first.outbox()
    assert item.kind == "order_status"
    assert item.payload["event"]["to_status"] == "accepted"
    assert await other.ack([item.id]) == 0
    assert await first.ack([item.id]) == 1
    assert await first.outbox() == []


async def test_operational_error_becomes_unavailable() -> None:
    sessions = async_sessionmaker()
    attempts = 0

    @event.listens_for(sessions.class_.sync_session_class, "do_orm_execute")
    def fail(*args: object) -> None:
        nonlocal attempts
        attempts += 1
        raise OperationalError("select", {}, Exception("database unavailable"))

    try:
        with pytest.raises(RetailUnavailable) as error:
            await LocalRetailAdapter(uuid.uuid4(), sessions, FakePushSender()).catalogue()
        assert isinstance(error.value.__cause__, OperationalError)
        assert attempts == 1
    finally:
        event.remove(sessions.class_.sync_session_class, "do_orm_execute", fail)
