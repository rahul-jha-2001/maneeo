import hashlib
import uuid

from sqlalchemy import select, text

from src.bot_api.models import BotKey
from src.shared.database import async_session_factory
from src.shared.idempotency_models import IdempotencyRecord
from tests.bot_flow import create_bot_key
from tests.orders_flow import api, store
from tests.orders_helpers import register_member


async def test_create_returns_key_once_and_list_hides_it() -> None:
    async with api() as c:
        _, h = await store(c)
        r = await c.post("/api/v1/bot-keys", json={"label": "Main bot"}, headers=h)
        assert r.status_code == 201, r.text
        key = r.json()["key"]
        assert key.startswith("mbk_") and len(key) == 47
        assert r.json()["key_prefix"] == key[:12]

        listed_response = await c.get("/api/v1/bot-keys", headers=h)
        assert listed_response.status_code == 200, listed_response.text
        listed = listed_response.json()["keys"]
        assert [k["label"] for k in listed] == ["Main bot"]
        assert "key" not in listed[0] and key not in str(listed)


async def test_third_live_key_is_refused_until_one_is_revoked() -> None:
    async with api() as c:
        _, h = await store(c)
        first = await c.post("/api/v1/bot-keys", json={"label": "one"}, headers=h)
        second = await c.post("/api/v1/bot-keys", json={"label": "two"}, headers=h)
        assert first.status_code == 201 and second.status_code == 201

        third = await c.post("/api/v1/bot-keys", json={"label": "three"}, headers=h)
        assert third.status_code == 409
        assert third.json()["error"]["code"] == "bot_key_limit"

        revoked = await c.delete(f"/api/v1/bot-keys/{first.json()['id']}", headers=h)
        assert revoked.status_code == 204

        retried = await c.post("/api/v1/bot-keys", json={"label": "three"}, headers=h)
        assert retried.status_code == 201


async def test_revoke_is_idempotent_and_store_scoped() -> None:
    async with api() as c:
        _, h = await store(c)
        created = await c.post("/api/v1/bot-keys", json={"label": "bot"}, headers=h)
        key_id = uuid.UUID(created.json()["id"])

        assert (await c.delete(f"/api/v1/bot-keys/{key_id}", headers=h)).status_code == 204
        async with async_session_factory() as s:
            revoked_at = await s.scalar(select(BotKey.revoked_at).where(BotKey.id == key_id))
        assert revoked_at is not None

        assert (await c.delete(f"/api/v1/bot-keys/{key_id}", headers=h)).status_code == 204
        async with async_session_factory() as s:
            again = await s.scalar(select(BotKey.revoked_at).where(BotKey.id == key_id))
        assert again == revoked_at

        _, other_h = await store(c, uid="other-owner", phone="+919800000098")
        foreign = await c.delete(f"/api/v1/bot-keys/{key_id}", headers=other_h)
        assert foreign.status_code == 404
        assert foreign.json()["error"]["code"] == "bot_key_not_found"


async def test_only_the_owner_manages_keys() -> None:
    async with api() as c:
        _, h = await store(c)
        created = await c.post("/api/v1/bot-keys", json={"label": "bot"}, headers=h)
        key_id = created.json()["id"]
        cashier = await register_member(
            c, owner_headers=h, uid="cashier-bot", phone="+919800000320", role="cashier"
        )

        assert (
            await c.post("/api/v1/bot-keys", json={"label": "nope"}, headers=cashier)
        ).status_code == 403
        assert (await c.get("/api/v1/bot-keys", headers=cashier)).status_code == 403
        assert (await c.delete(f"/api/v1/bot-keys/{key_id}", headers=cashier)).status_code == 403


async def test_plaintext_key_is_not_stored() -> None:
    async with api() as c:
        _, h = await store(c)
        key = await create_bot_key(c, h)

        async with async_session_factory() as s:
            columns = (
                (
                    await s.execute(
                        text(
                            "select column_name from information_schema.columns "
                            "where table_name = 'bot_keys'"
                        )
                    )
                )
                .scalars()
                .all()
            )
            assert "key" not in columns

            bot_keys = (await s.execute(select(BotKey))).scalars().all()
            for row in bot_keys:
                assert key not in {
                    row.key_prefix,
                    row.key_hash,
                    row.label,
                }

            records = (await s.execute(select(IdempotencyRecord))).scalars().all()
            for record in records:
                assert key not in {
                    record.scope_type,
                    record.scope_id,
                    record.route_template,
                    record.request_hash,
                    record.response_body or "",
                }

        # The stored hash is the SHA-256 of the key, not the key itself.
        async with async_session_factory() as s:
            stored = (await s.execute(select(BotKey.key_hash))).scalars().all()
        assert stored == [hashlib.sha256(key.encode()).hexdigest()]
