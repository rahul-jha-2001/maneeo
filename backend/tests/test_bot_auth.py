from datetime import timedelta

from sqlalchemy import select, update

from src.bot_api.keys import hash_key
from src.bot_api.models import BotKey
from src.shared.database import async_session_factory
from src.shared.models import utc_now
from tests.bot_flow import bot_headers, create_bot_key
from tests.orders_flow import api, store


def error_code(response) -> str:
    code: str = response.json()["error"]["code"]
    return code


async def test_bot_key_reads_its_own_store_and_ignores_x_store_id() -> None:
    async with api() as c:
        sid, h = await store(c)
        other_sid, _ = await store(c, uid="other-owner", phone="+919800000098")
        key = await create_bot_key(c, h)

        r = await c.get(
            "/api/v1/bot/store",
            headers={**bot_headers(key), "X-Store-ID": other_sid},
        )
        assert r.status_code == 200, r.text
        assert r.json()["store_id"] == sid
        assert r.json()["name"] == "Test Supermarket"


async def test_missing_and_bad_keys() -> None:
    async with api() as c:
        missing = await c.get("/api/v1/bot/store")
        assert missing.status_code == 401
        assert error_code(missing) == "bot_key_required"

        short = await c.get("/api/v1/bot/store", headers={"X-Bot-Key": "mbk_short"})
        assert short.status_code == 401
        assert error_code(short) == "invalid_bot_key"

        unknown = await c.get("/api/v1/bot/store", headers={"X-Bot-Key": "mbk_" + "a" * 43})
        assert unknown.status_code == 401
        assert error_code(unknown) == "invalid_bot_key"


async def test_staff_token_cannot_use_bot_routes() -> None:
    async with api() as c:
        _, h = await store(c)
        r = await c.get("/api/v1/bot/store", headers=h)
        assert r.status_code == 401
        assert error_code(r) == "bot_key_required"


async def test_bot_key_cannot_use_staff_routes() -> None:
    async with api() as c:
        sid, h = await store(c)
        key = await create_bot_key(c, h)
        r = await c.get(
            "/api/v1/orders",
            headers={**bot_headers(key), "X-Store-ID": sid},
        )
        assert r.status_code == 401
        assert error_code(r) == "authentication_required"


async def test_revoked_key_stops_on_next_request() -> None:
    async with api() as c:
        _, h = await store(c)
        created = await c.post("/api/v1/bot-keys", json={"label": "bot"}, headers=h)
        key = created.json()["key"]
        key_id = created.json()["id"]

        assert (await c.get("/api/v1/bot/store", headers=bot_headers(key))).status_code == 200
        assert (await c.delete(f"/api/v1/bot-keys/{key_id}", headers=h)).status_code == 204

        revoked = await c.get("/api/v1/bot/store", headers=bot_headers(key))
        assert revoked.status_code == 401
        assert error_code(revoked) == "invalid_bot_key"


async def test_last_used_at_is_throttled() -> None:
    async with api() as c:
        _, h = await store(c)
        key = await create_bot_key(c, h)
        key_hash = hash_key(key)

        async def last_used() -> object:
            async with async_session_factory() as s:
                return await s.scalar(
                    select(BotKey.last_used_at).where(BotKey.key_hash == key_hash)
                )

        assert (await c.get("/api/v1/bot/store", headers=bot_headers(key))).status_code == 200
        first = await last_used()
        assert first is not None

        assert (await c.get("/api/v1/bot/store", headers=bot_headers(key))).status_code == 200
        second = await last_used()
        assert second == first

        async with async_session_factory() as s:
            await s.execute(
                update(BotKey)
                .where(BotKey.key_hash == key_hash)
                .values(last_used_at=utc_now() - timedelta(minutes=6))
            )
            await s.commit()

        assert (await c.get("/api/v1/bot/store", headers=bot_headers(key))).status_code == 200
        third = await last_used()
        assert third is not None and third > second  # type: ignore[operator]
