import uuid

from tests.bot.retail.helpers import place_body
from tests.bot_flow import bot_headers, create_bot_key
from tests.orders_flow import api, store, sugar


async def test_place_creates_a_placed_order_and_replay_returns_it() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        idempotency = str(uuid.uuid4())

        headers = {**bot_headers(key), "Idempotency-Key": idempotency}
        first = await c.post("/api/v1/bot/orders", headers=headers, json=place_body(pid, oid))
        assert first.status_code == 201, first.text
        order = first.json()
        assert order["status"] == "placed"
        assert order["number"] == 1
        assert order["placed_total_paise"] == 22500

        replay = await c.post("/api/v1/bot/orders", headers=headers, json=place_body(pid, oid))
        assert replay.status_code == 201, replay.text
        assert replay.json()["id"] == order["id"]

        listing = await c.get("/api/v1/orders", headers=h)
        assert listing.status_code == 200, listing.text
        assert len(listing.json()["items"]) == 1


async def test_same_key_different_body_conflicts() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        idempotency = str(uuid.uuid4())
        headers = {**bot_headers(key), "Idempotency-Key": idempotency}

        first = await c.post("/api/v1/bot/orders", headers=headers, json=place_body(pid, oid))
        assert first.status_code == 201, first.text

        second = await c.post(
            "/api/v1/bot/orders",
            headers=headers,
            json=place_body(pid, oid, quantity=2000, expected_total_paise=30000),
        )
        assert second.status_code == 409
        assert second.json()["error"]["code"] == "idempotency_conflict"


async def test_changed_total_writes_nothing_and_the_key_is_reusable() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        idempotency = str(uuid.uuid4())
        headers = {**bot_headers(key), "Idempotency-Key": idempotency}

        wrong = await c.post(
            "/api/v1/bot/orders",
            headers=headers,
            json=place_body(pid, oid, expected_total_paise=20000),
        )
        assert wrong.status_code == 409
        error = wrong.json()["error"]
        assert error["code"] == "order_total_changed"
        assert error["details"]["total_paise"] == 22500
        assert error["details"]["lines"][0]["line_total_paise"] == 22500

        assert (await c.get("/api/v1/orders", headers=h)).json()["items"] == []

        right = await c.post("/api/v1/bot/orders", headers=headers, json=place_body(pid, oid))
        assert right.status_code == 201, right.text


async def test_null_name_uses_the_phone_placeholder() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        phone = "+919811100007"

        unnamed = await c.post(
            "/api/v1/bot/orders",
            headers={**bot_headers(key), "Idempotency-Key": str(uuid.uuid4())},
            json=place_body(pid, oid, name=None, phone=phone),
        )
        assert unnamed.status_code == 201, unnamed.text

        customer = await c.get(f"/api/v1/bot/customers/{phone}", headers=bot_headers(key))
        assert customer.json()["name"] is None

        named = await c.post(
            "/api/v1/bot/orders",
            headers={**bot_headers(key), "Idempotency-Key": str(uuid.uuid4())},
            json=place_body(pid, oid, name="Ravi", phone=phone),
        )
        assert named.status_code == 201, named.text
        customer = await c.get(f"/api/v1/bot/customers/{phone}", headers=bot_headers(key))
        assert customer.json()["name"] == "Ravi"


async def test_place_errors_pass_through() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        no_address = await c.post(
            "/api/v1/bot/orders",
            headers={**bot_headers(key), "Idempotency-Key": str(uuid.uuid4())},
            json=place_body(pid, oid, fulfilment="delivery", address=None),
        )
        assert no_address.status_code == 422
        assert no_address.json()["error"]["code"] == "delivery_address_required"

        empty = await c.post(
            "/api/v1/bot/orders",
            headers={**bot_headers(key), "Idempotency-Key": str(uuid.uuid4())},
            json=place_body(pid, oid, lines=[]),
        )
        assert empty.status_code == 422
        assert empty.json()["error"]["code"] == "empty_order"


async def test_idempotency_key_required() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        r = await c.post(
            "/api/v1/bot/orders",
            headers=bot_headers(key),
            json=place_body(pid, oid),
        )
        assert r.status_code == 400
        assert r.json()["error"]["code"] == "idempotency_key_required"
