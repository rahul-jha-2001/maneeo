import socket
import uuid
from collections.abc import AsyncIterator, Callable

import pytest
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.exc import TimeoutError as DatabaseTimeout
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from src.bot.retail.local import LocalRetailAdapter, failure_reason
from src.bot.retail.port import OrderTotalChanged, RetailRefused, RetailUnavailable
from src.bot.retail.schemas import BotPlaceOrderRequest
from src.devices.push import PushSender
from src.shared.database import async_session_factory
from tests.bot.retail.helpers import place_body
from tests.conftest import FakePushSender
from tests.orders_flow import act, api, deactivate, packed, store, sugar


@pytest.fixture
async def adapter() -> AsyncIterator[Callable[[str], LocalRetailAdapter]]:
    adapters: list[LocalRetailAdapter] = []

    def make(store_id: str) -> LocalRetailAdapter:
        local = LocalRetailAdapter(uuid.UUID(store_id), async_session_factory, FakePushSender())
        adapters.append(local)
        return local

    yield make
    for local in adapters:
        await local.drain()


def payload(product: uuid.UUID, option: uuid.UUID, *, total: int = 22500) -> BotPlaceOrderRequest:
    return BotPlaceOrderRequest.model_validate(
        place_body(product, option, expected_total_paise=total)
    )


async def test_catalogue_cached_until_revision_moves(
    adapter: Callable[[str], LocalRetailAdapter],
) -> None:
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


async def test_place_order_once_and_replay_pushes_once(
    monkeypatch: pytest.MonkeyPatch, adapter: Callable[[str], LocalRetailAdapter]
) -> None:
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
    await local.drain()
    assert pushed == [first.id]


async def test_total_changed_maps_and_key_reusable(
    adapter: Callable[[str], LocalRetailAdapter],
) -> None:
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


async def test_refusal_maps_to_retail_refused(adapter: Callable[[str], LocalRetailAdapter]) -> None:
    async with api() as client:
        store_id, headers = await store(client)
        product, option = await sugar(client, headers)
    await deactivate(product)
    with pytest.raises(RetailRefused) as error:
        await adapter(store_id).place_order(payload(product, option), uuid.uuid4())
    assert error.value.code == "product_inactive"


async def test_customer_and_orders_scoped_to_store(
    adapter: Callable[[str], LocalRetailAdapter],
) -> None:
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


async def test_outbox_and_ack(adapter: Callable[[str], LocalRetailAdapter]) -> None:
    async with api() as client:
        first_id, headers = await store(client)
        other_id, _ = await store(client, uid="other-owner", phone="+919800000098")
        product, option = await sugar(client, headers)
        first, other = adapter(first_id), adapter(other_id)
        order = await first.place_order(payload(product, option), uuid.uuid4())
        response = await act(client, headers, order.id, "accept")
        assert response.status_code == 200, response.text

    assert await other.outbox() == []  # one store never sees another's events
    (item,) = await first.outbox()
    assert item.kind == "order_status"
    assert item.payload["event"]["to_status"] == "accepted"
    assert await other.ack([item.id]) == 0
    assert await first.ack([item.id]) == 1
    assert await first.outbox() == []


@pytest.mark.parametrize("limit", [-1, 0, 101])
async def test_outbox_rejects_invalid_limit(
    adapter: Callable[[str], LocalRetailAdapter], limit: int
) -> None:
    # A bad limit is a caller bug, not a business refusal the poller should act on.
    with pytest.raises(ValueError, match="limit"):
        await adapter(str(uuid.uuid4())).outbox(limit)


async def test_ack_rejects_an_oversized_batch(
    adapter: Callable[[str], LocalRetailAdapter],
) -> None:
    with pytest.raises(ValueError, match="ack"):
        await adapter(str(uuid.uuid4())).ack(list(range(1, 102)))


async def test_operational_error_becomes_unavailable(caplog: pytest.LogCaptureFixture) -> None:
    with socket.socket() as closed_port:
        closed_port.bind(("127.0.0.1", 0))
        port = closed_port.getsockname()[1]
        engine = create_async_engine(
            f"postgresql+psycopg://postgres@127.0.0.1:{port}/unused",
            connect_args={"connect_timeout": 2},
        )
        store_id = uuid.uuid4()
        local = LocalRetailAdapter(store_id, async_sessionmaker(engine), FakePushSender())
        try:
            with pytest.raises(RetailUnavailable) as error:
                await local.catalogue()
            assert isinstance(error.value.__cause__, OperationalError)
            logged = [
                record.message for record in caplog.records if str(store_id) in record.message
            ]
            assert len(logged) == 1
            # A connection failure has no SQLSTATE: the driver's reason is what makes it fixable.
            assert "Connection refused" in logged[0]
        finally:
            await engine.dispose()


async def test_catalogue_refreshes_on_catalog_revision(
    adapter: Callable[[str], LocalRetailAdapter],
) -> None:
    async with api() as client:
        store_id, headers = await store(client)
        await sugar(client, headers)
        local = adapter(store_id)
        first = await local.catalogue()
        await sugar(client, headers, name="Brown sugar")
    second = await local.catalogue()
    assert second.catalog_revision > first.catalog_revision
    assert {product.name for product in second.products} == {"Sugar", "Brown sugar"}


async def test_past_orders_include_completed_orders_only(
    adapter: Callable[[str], LocalRetailAdapter],
) -> None:
    async with api() as client:
        store_id, headers = await store(client)
        product, option = await sugar(client, headers)
        local = adapter(store_id)
        request = payload(product, option)
        completed = await local.place_order(request, uuid.uuid4())
        await local.place_order(request, uuid.uuid4())
        await packed(client, headers, completed.id, [1500])
        handover = await act(client, headers, completed.id, "hand-over")
        assert handover.status_code == 200, handover.text
        paid = await act(
            client,
            headers,
            completed.id,
            "pay",
            {"method": "cash", "amount_tendered_paise": 22500},
        )
        assert paid.status_code == 200, paid.text
    assert [order.id for order in await local.customer_orders(request.customer_phone, "past")] == [
        completed.id
    ]


class _Diag:
    message_primary = 'duplicate key value violates unique constraint "uq_customers_phone"'


class _ServerError(Exception):
    sqlstate = "23505"
    diag = _Diag()

    def __str__(self) -> str:
        return (
            'duplicate key value violates unique constraint "uq_customers_phone"\n'
            "DETAIL:  Key (phone_number)=(+919811100001) already exists."
        )


def test_failure_reason_keeps_row_data_out_of_logs() -> None:
    error = IntegrityError("INSERT ...", {"phone": "+919811100001"}, _ServerError())
    reason = failure_reason(error)
    assert reason == (
        "IntegrityError SQLSTATE 23505: duplicate key value violates unique constraint "
        '"uq_customers_phone"'
    )
    assert "+91981" not in reason


def test_failure_reason_for_pool_timeout() -> None:
    reason = failure_reason(DatabaseTimeout("QueuePool limit of size 5 overflow 10 reached"))
    assert reason == "TimeoutError: QueuePool limit of size 5 overflow 10 reached"


async def test_drain_gives_up_on_a_hung_push_and_ignores_finished_ones() -> None:
    import asyncio

    local = LocalRetailAdapter(uuid.uuid4(), async_session_factory, FakePushSender())
    hung = asyncio.create_task(asyncio.sleep(3600))
    finished = asyncio.create_task(asyncio.sleep(0))
    local._tasks.update({hung, finished})

    await asyncio.wait_for(local.drain(timeout=0.05), timeout=2)

    assert hung.cancelled()
    assert finished.done() and not finished.cancelled()
