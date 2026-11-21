import uuid
from typing import Any

import pytest
from sqlalchemy import func, select

from src.bot.retail.placement import Placed, place_bot_order
from src.bot.retail.port import RetailRefused
from src.bot.retail.schemas import BotPlaceOrderRequest
from src.orders.models import Order
from src.shared.database import async_session_factory
from src.shared.errors import AppException, OrderTotalChangedException
from tests.bot.retail.helpers import local_retail, place_body
from tests.orders_flow import api, store, sugar


async def seed() -> tuple[uuid.UUID, uuid.UUID, uuid.UUID]:
    async with api() as client:
        store_id, headers = await store(client)
        product_id, option_id = await sugar(client, headers)
    return uuid.UUID(store_id), product_id, option_id


async def place(
    target: tuple[uuid.UUID, uuid.UUID, uuid.UUID], key: uuid.UUID, **body: Any
) -> Placed:
    store_id, product_id, option_id = target
    payload = BotPlaceOrderRequest.model_validate(place_body(product_id, option_id, **body))
    async with async_session_factory() as db:
        return await place_bot_order(db, store_id=store_id, payload=payload, idempotency_key=key)


async def order_count(store_id: uuid.UUID) -> int:
    async with async_session_factory() as db:
        return (
            await db.scalar(
                select(func.count()).select_from(Order).where(Order.store_id == store_id)
            )
        ) or 0


async def test_place_creates_order_then_replay_returns_it() -> None:
    target = await seed()
    key = uuid.uuid4()
    first = await place(target, key)
    assert first.created_now
    assert first.order.status == "placed"
    assert first.order.number == 1
    replay = await place(target, key)
    assert not replay.created_now
    assert replay.order_id == first.order_id
    assert replay.order == first.order
    assert await order_count(target[0]) == 1


async def test_changed_total_keeps_nothing_and_key_is_reusable() -> None:
    target = await seed()
    key = uuid.uuid4()
    with pytest.raises(OrderTotalChangedException) as error:
        await place(target, key, expected_total_paise=1)
    assert error.value.details["total_paise"] == 22500
    assert await order_count(target[0]) == 0
    assert (await place(target, key)).created_now


async def test_same_key_different_body_conflicts() -> None:
    target = await seed()
    key = uuid.uuid4()
    await place(target, key)
    with pytest.raises(AppException) as error:
        await place(target, key, quantity=1000)
    assert error.value.code == "idempotency_conflict"


async def test_null_name_uses_the_phone_placeholder() -> None:
    store_id, product, option = await seed()
    retail = local_retail(str(store_id))
    phone = "+919811100007"
    for name in (None, "Ravi"):
        await retail.place_order(
            BotPlaceOrderRequest.model_validate(
                place_body(product, option, name=name, phone=phone)
            ),
            uuid.uuid4(),
        )
        await retail.drain()
        assert (await retail.customer(phone)).name == name


async def test_place_errors_pass_through() -> None:
    store_id, product, option = await seed()
    retail = local_retail(str(store_id))
    for body, code in (
        (place_body(product, option, fulfilment="delivery"), "delivery_address_required"),
        (place_body(product, option, lines=[]), "empty_order"),
    ):
        with pytest.raises(RetailRefused) as error:
            await retail.place_order(BotPlaceOrderRequest.model_validate(body), uuid.uuid4())
        assert error.value.code == code
