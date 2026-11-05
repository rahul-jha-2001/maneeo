"""ManeeoClient tests against an httpx MockTransport fake backend."""

import uuid

import httpx
import pytest

from maneeo_bot.api_types import PlaceLine, PlaceOrder
from maneeo_bot.client import (
    BackendUnavailable,
    BotApiError,
    ManeeoClient,
    OrderTotalChanged,
)

KEY = "mbk_test_secret_key"


def handler_store(request: httpx.Request) -> httpx.Response:
    return httpx.Response(200, json={"store_id": str(uuid.uuid4()), "name": "Sharma Store"})


def make_client(handler, **kwargs) -> ManeeoClient:
    return ManeeoClient("http://backend", KEY, transport=httpx.MockTransport(handler), **kwargs)


async def test_store_reads_the_store() -> None:
    client = make_client(handler_store)
    store = await client.store()
    assert store.name == "Sharma Store"
    await client.aclose()


async def test_catalogue_uses_etag_cache() -> None:
    seen = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request.headers.get("if-none-match"))
        if request.headers.get("if-none-match") == "c1-s1":
            return httpx.Response(304)
        return httpx.Response(
            200,
            json={"catalog_revision": 1, "stock_revision": 1, "products": []},
            headers={"ETag": "c1-s1"},
        )

    client = make_client(handler)
    first = await client.catalogue()
    second = await client.catalogue()
    assert first is second
    assert seen == [None, "c1-s1"]
    await client.aclose()


async def test_place_retries_with_the_same_idempotency_key() -> None:
    keys = []

    def handler(request: httpx.Request) -> httpx.Response:
        keys.append(request.headers.get("idempotency-key"))
        if len(keys) == 1:
            return httpx.Response(503, json={"error": {"code": "internal", "message": "x"}})
        return httpx.Response(
            201,
            json={
                "id": str(uuid.uuid4()),
                "number": 1,
                "status": "placed",
                "fulfilment": "pickup",
                "delivery_address": None,
                "status_reason": None,
                "placed_total_paise": 2800,
                "bill_total_paise": None,
                "created_at": "2026-11-04T10:00:00Z",
                "lines": [],
            },
        )

    client = make_client(handler)
    order = await client.place_order(
        PlaceOrder(
            customer_phone="+919800000001",
            fulfilment="pickup",
            expected_total_paise=2800,
            lines=[
                PlaceLine(
                    product_id=str(uuid.uuid4()),
                    selling_option_id=str(uuid.uuid4()),
                    base_quantity=1000,
                )
            ],
        ),
        uuid.uuid4(),
    )
    assert order.number == 1
    assert len(keys) == 2 and keys[0] == keys[1] and keys[0] is not None
    await client.aclose()


async def test_total_changed_is_typed() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            409,
            json={
                "error": {
                    "code": "order_total_changed",
                    "message": "total changed",
                    "details": {
                        "total_paise": 22500,
                        "lines": [
                            {
                                "product_id": str(uuid.uuid4()),
                                "selling_option_id": str(uuid.uuid4()),
                                "unit_price_paise": 15000,
                                "priced_base_quantity": 1000,
                                "line_total_paise": 22500,
                            }
                        ],
                    },
                }
            },
        )

    client = make_client(handler)
    with pytest.raises(OrderTotalChanged) as info:
        await client.place_order(
            PlaceOrder(
                customer_phone="+919800000001",
                fulfilment="pickup",
                expected_total_paise=20000,
                lines=[
                    PlaceLine(
                        product_id=str(uuid.uuid4()),
                        selling_option_id=str(uuid.uuid4()),
                        base_quantity=1000,
                    )
                ],
            ),
            uuid.uuid4(),
        )
    assert info.value.total_paise == 22500
    assert info.value.lines[0]["line_total_paise"] == 22500
    assert info.value.code == "order_total_changed"
    assert info.value.status == 409
    await client.aclose()


async def test_errors_never_contain_the_key() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(401, json={"error": {"code": "invalid_bot_key", "message": "nope"}})

    client = make_client(handler)
    with pytest.raises(BotApiError) as info:
        await client.customer("+919800000001")
    assert info.value.code == "invalid_bot_key"
    assert KEY not in str(info.value)
    assert KEY not in repr(info.value)
    await client.aclose()


async def test_connection_failure_raises_backend_unavailable() -> None:
    attempts = []

    def handler(request: httpx.Request) -> httpx.Response:
        attempts.append(1)
        raise httpx.ConnectError("down", request=request)

    client = make_client(handler)
    with pytest.raises(BackendUnavailable):
        await client.store()
    assert len(attempts) == 3
    await client.aclose()


async def test_outbox_and_ack_round_trip() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/outbox"):
            return httpx.Response(
                200,
                json={
                    "events": [
                        {
                            "id": 3,
                            "order_id": str(uuid.uuid4()),
                            "customer_phone": "+919800000001",
                            "kind": "order_status",
                            "payload": {"event": {}, "order": None},
                            "created_at": "2026-11-04T10:00:00Z",
                        }
                    ]
                },
            )
        return httpx.Response(200, json={"acked": 1})

    client = make_client(handler)
    events = await client.outbox()
    assert events[0].id == 3
    assert await client.ack([3]) == 1
    await client.aclose()


async def test_catalogue_connection_error_is_backend_unavailable() -> None:
    from maneeo_bot.client import BackendUnavailable

    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("down", request=request)

    client = make_client(handler)
    with pytest.raises(BackendUnavailable):
        await client.catalogue()
    with pytest.raises(BackendUnavailable):
        await client.ack([1])
    await client.aclose()
