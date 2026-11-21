"""A new order pushes to the phones of the store's order managers."""

import logging
import uuid

import pytest
from sqlalchemy import select, update

from src.devices.models import DevicePushToken
from src.shared.database import async_session_factory
from tests.bot.retail.helpers import place_body
from tests.bot_flow import bot_headers, create_bot_key
from tests.conftest import FakePushSender
from tests.draft_sync_helpers import create_product
from tests.orders_flow import api, store, sugar
from tests.orders_helpers import register_member

pytestmark = pytest.mark.asyncio

URL = "/api/v1/devices/push-token"


async def _register(c, headers: dict[str, str], token: str, language: str | None = None) -> None:
    body = {"device_id": str(uuid.uuid4()), "fcm_token": token}
    if language is not None:
        body["language"] = language
    res = await c.put(URL, headers=headers, json=body)
    assert res.status_code == 204, res.text


async def _place(c, key: str, body: dict, idem: str | None = None):
    headers = {**bot_headers(key), "Idempotency-Key": idem or str(uuid.uuid4())}
    return await c.post("/api/v1/bot/orders", headers=headers, json=body)


async def _team(c):
    sid, owner = await store(c)
    cashier = await register_member(
        c, owner_headers=owner, uid="cashier-1", phone="+919800000011", role="cashier"
    )
    inventory = await register_member(
        c, owner_headers=owner, uid="inv-1", phone="+919800000012", role="inventory"
    )
    await _register(c, owner, "tok-owner")
    await _register(c, cashier, "tok-cashier")
    await _register(c, inventory, "tok-inventory")
    return sid, owner


async def test_new_order_pushes_to_owner_and_cashier_not_inventory(fake_push_sender) -> None:
    async with api() as c:
        sid, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text
        order = res.json()

    msgs = fake_push_sender.sent
    assert sorted(m.token for m in msgs) == ["tok-cashier", "tok-owner"]
    for m in msgs:
        assert m.title == "New order #1"
        assert m.body == "₹225 · Pickup"
        assert m.data == {"type": "order_placed", "order_id": order["id"], "number": "1"}


async def test_delivery_order_body_says_delivery(fake_push_sender) -> None:
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(
            c, key, place_body(pid, oid, fulfilment="delivery", address="12 MG Road")
        )
        assert res.status_code == 201, res.text
    assert fake_push_sender.sent[0].body == "₹225 · Delivery"


async def test_paise_are_shown(fake_push_sender) -> None:
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await create_product(
            c, owner, name="Ghee", units_per_input=1000, price_paise=22550, kind="fixed"
        )
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid, quantity=1000, expected_total_paise=22550))
        assert res.status_code == 201, res.text
    assert fake_push_sender.sent[0].body == "₹225.50 · Pickup"


async def test_replay_sends_no_push(fake_push_sender) -> None:
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        idem = str(uuid.uuid4())
        first = await _place(c, key, place_body(pid, oid), idem)
        replay = await _place(c, key, place_body(pid, oid), idem)
        assert first.status_code == 201 and replay.status_code == 201
    assert len(fake_push_sender.sent) == 2  # owner + cashier, once


async def test_total_changed_sends_no_push(fake_push_sender) -> None:
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid, expected_total_paise=1))
        assert res.status_code == 409, res.text
    assert fake_push_sender.sent == []


async def test_push_failure_never_fails_the_order(fake_push_sender) -> None:
    fake_push_sender.raises = RuntimeError("fcm down")
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text
        listing = await c.get("/api/v1/orders", headers=owner)
        assert [o["id"] for o in listing.json()["items"]] == [res.json()["id"]]


async def test_rejected_tokens_are_deleted(fake_push_sender) -> None:
    fake_push_sender.rejected = ["tok-cashier"]
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text

    async with async_session_factory() as s:
        tokens = sorted((await s.execute(select(DevicePushToken.fcm_token))).scalars())
    assert tokens == ["tok-inventory", "tok-owner"]


async def test_other_stores_tokens_get_nothing(fake_push_sender) -> None:
    async with api() as c:
        _, owner = await _team(c)
        _, other = await store(c, uid="other-owner", phone="+919800000077")
        await _register(c, other, "tok-other")
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text
    assert "tok-other" not in [m.token for m in fake_push_sender.sent]
    assert len(fake_push_sender.sent) == 2


async def test_a_shared_token_from_another_store_stops_getting_pushes(fake_push_sender) -> None:
    async with api() as c:
        _, owner_a = await store(c)
        _, owner_b = await store(c, uid="other-owner", phone="+919800000077")
        await _register(c, owner_a, "tok-x")
        await _register(c, owner_b, "tok-x")
        pid, oid = await sugar(c, owner_a)
        key = await create_bot_key(c, owner_a)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text
    assert "tok-x" not in [m.token for m in fake_push_sender.sent]


async def test_one_message_per_distinct_token(fake_push_sender) -> None:
    async with api() as c:
        _, owner = await _team(c)
        async with async_session_factory() as s:
            await s.execute(update(DevicePushToken).values(fcm_token="tok-dup"))
            await s.commit()
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text
    assert [m.token for m in fake_push_sender.sent] == ["tok-dup"]


async def test_each_push_is_logged_without_tokens(
    fake_push_sender, caplog: pytest.LogCaptureFixture
) -> None:
    fake_push_sender.rejected = ["tok-cashier"]
    fake_push_sender.failed = 2
    caplog.set_level(logging.INFO)
    async with api() as c:
        _, owner = await _team(c)
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid))
        assert res.status_code == 201, res.text
    lines = [r.getMessage() for r in caplog.records if "push.new_order_sent" in r.getMessage()]
    assert lines == [f"push.new_order_sent order_id={res.json()['id']} sent=2 failed=2 pruned=1"]
    assert all("tok-" not in r.getMessage() for r in caplog.records if r.name == "src.devices.push")


async def test_push_text_follows_each_phones_language(
    fake_push_sender: FakePushSender,
) -> None:
    async with api() as c:
        _, owner = await store(c)
        cashier = await register_member(
            c, owner_headers=owner, uid="cashier-1", phone="+919800000011", role="cashier"
        )
        await _register(c, owner, "tok-hi", language="hi")
        await _register(c, cashier, "tok-or", language="or")
        pid, oid = await sugar(c, owner)
        key = await create_bot_key(c, owner)
        res = await _place(c, key, place_body(pid, oid, fulfilment="delivery", address="12 Lane"))
        assert res.status_code == 201, res.text

    by_token = {m.token: m for m in fake_push_sender.sent}
    assert by_token["tok-hi"].title == "नया ऑर्डर #1"
    assert by_token["tok-hi"].body == "₹225 · डिलीवरी"
    # Odia has no translation yet: English.
    assert by_token["tok-or"].title == "New order #1"
    assert by_token["tok-or"].body == "₹225 · Delivery"
