import asyncio
import uuid
from collections.abc import AsyncIterator
from datetime import timedelta
from urllib.parse import parse_qs, urlsplit

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.onboarding.models import WhatsAppCredential, WhatsAppSignupSession
from src.main import app
from src.shared.config import get_settings
from src.shared.models import utc_now
from tests.orders_flow import store

ROOT = "/api/v1/stores/current/whatsapp"
PAGE = "/whatsapp/onboarding"
SITE = "https://shop.test"


@pytest.fixture
async def browser(
    signup_config: None, monkeypatch: pytest.MonkeyPatch
) -> AsyncIterator[AsyncClient]:
    monkeypatch.setenv("PUBLIC_BASE_URL", SITE)
    monkeypatch.setenv("BOT_ENABLED", "true")
    monkeypatch.setenv("WHATSAPP_APP_SECRET", "test-only")
    get_settings.cache_clear()
    async with AsyncClient(transport=ASGITransport(app=app), base_url=SITE) as client:
        client.headers["Origin"] = SITE
        yield client
    get_settings.cache_clear()


async def start(client: AsyncClient, headers: dict[str, str]) -> dict[str, str]:
    h = {**headers, "Idempotency-Key": str(uuid.uuid4())}
    response = await client.post(ROOT + "/signup-sessions", json={}, headers=h)
    assert response.status_code == 201
    assert response.headers["cache-control"] == "no-store"
    assert (
        await client.post(ROOT + "/signup-sessions", json={}, headers=h)
    ).json() == response.json()
    fragment = parse_qs(urlsplit(response.json()["launch_url"]).fragment)
    return {"session_id": fragment["session"][0], "handoff_secret": fragment["handoff"][0]}


async def redeem(client: AsyncClient, data: dict[str, str]) -> None:
    r = await client.post(PAGE + "/handoff", json=data)
    assert r.status_code == 200
    cookie = r.headers["set-cookie"].lower()
    assert all(x in cookie for x in ("secure", "httponly", "samesite=strict", "path=" + PAGE))
    assert "domain=" not in cookie
    client.headers["X-CSRF-Token"] = r.json()["csrf_token"]


async def test_staff_status_only(browser: AsyncClient, db: AsyncSession) -> None:
    _, h = await store(browser)
    await db.execute(text("UPDATE store_memberships SET membership_type='staff'"))
    await db.commit()
    assert (await browser.get(ROOT, headers=h)).json()["status"] == "disconnected"
    h["Idempotency-Key"] = str(uuid.uuid4())
    assert (await browser.post(ROOT + "/signup-sessions", headers=h, json={})).status_code == 403


async def test_handoff_store_origin_csrf_and_reuse(browser: AsyncClient, db: AsyncSession) -> None:
    sid, h = await store(browser)
    data = await start(browser, h)
    assert data["handoff_secret"] not in str(
        (await db.execute(text("SELECT response_body FROM idempotency_records"))).all()
    )
    other, _ = await store(browser)
    browser.headers["X-Store-ID"] = other
    assert (
        await browser.post(PAGE + "/handoff", json=data, headers={"Origin": "https://evil.test"})
    ).status_code == 403
    await redeem(browser, data)
    assert (await browser.post(PAGE + "/handoff", json=data)).status_code == 409
    csrf = browser.headers.pop("X-CSRF-Token")
    assert (await browser.post(PAGE + "/cancel", json={})).status_code == 403
    assert (
        await browser.post(PAGE + "/cancel", json={}, headers={"X-CSRF-Token": csrf})
    ).status_code == 200
    row = await db.scalar(select(WhatsAppSignupSession))
    assert row and str(row.store_id) == sid and row.status == "cancelled"


async def test_expired_handoff(browser: AsyncClient, db: AsyncSession) -> None:
    _, h = await store(browser)
    data = await start(browser, h)
    row = await db.scalar(select(WhatsAppSignupSession))
    assert row and row.expires_at - row.created_at == timedelta(minutes=45)
    row.created_at = utc_now() - timedelta(hours=1)
    row.expires_at = utc_now() - timedelta(minutes=1)
    await db.commit()
    assert (await browser.post(PAGE + "/handoff", json=data)).status_code == 410


@pytest.mark.parametrize("code_first", [True, False])
async def test_join_once(
    browser: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch, code_first: bool
) -> None:
    _, h = await store(browser)
    await redeem(browser, await start(browser, h))
    from src.bot.onboarding import sessions

    async def exchange(
        store_id: uuid.UUID, code: str, redirect_uri: str | None = None
    ) -> WhatsAppCredential:
        return WhatsAppCredential(
            store_id=store_id, key_version="test", wrapped_data_key=b"x", encrypted_payload=b"y"
        )

    monkeypatch.setattr(sessions, "exchange", exchange)
    from src.bot.onboarding import provisioning

    async def defer(db: AsyncSession, s: WhatsAppSignupSession, number: str | None) -> None:
        return None

    monkeypatch.setattr(provisioning, "verify", defer)

    async def code() -> int:
        return (await browser.post(PAGE + "/code", json={"code": "opaque"})).status_code

    async def finish() -> int:
        return (await browser.post(PAGE + "/complete", json={"waba_id": "123"})).status_code

    if code_first:
        assert await code() == 200
        assert sorted(await asyncio.gather(finish(), finish())) == [200, 202]
    else:
        assert await finish() == 202
        assert await code() == 200
    row = await db.scalar(select(WhatsAppSignupSession))
    assert row and row.status == "processing" and row.processing_started_at and row.credential_id


@pytest.mark.parametrize(
    "field,value",
    [
        ("META_APP_ID", "  "),
        ("META_ES_CONFIG_ID", ""),
        ("WHATSAPP_KEK_CURRENT", "missing"),
        ("WHATSAPP_KEK_KEYS", '{"test":"invalid!"}'),
        ("WHATSAPP_KEK_KEYS", '{"test":"YQ=="}'),
    ],
)
async def test_invalid_setup(
    browser: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch, field: str, value: str
) -> None:
    """Reject unusable configuration before workers start or a handoff is issued."""
    from fastapi import FastAPI
    from langgraph.checkpoint.memory import InMemorySaver

    from src.bot.lifespan import start_bot

    _, h = await store(browser)
    monkeypatch.setenv(field, value)
    get_settings.cache_clear()
    h["Idempotency-Key"] = str(uuid.uuid4())
    response = await browser.post(ROOT + "/signup-sessions", headers=h, json={})
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "not_configured"
    assert not await db.scalar(select(WhatsAppSignupSession))
    with pytest.raises(ValueError, match="WhatsApp"):
        async with start_bot(FastAPI(), get_settings(), checkpointer=InMemorySaver()):
            pass


async def same_tab(
    browser: AsyncClient, monkeypatch: pytest.MonkeyPatch, granted: list[str]
) -> tuple[str, list[str | None]]:
    """Redeem a handoff with Meta faked. Return its state and each exchange's redirect_uri."""
    from src.bot.onboarding import meta_client, provisioning, sessions

    _, h = await store(browser)
    data = await start(browser, h)
    r = await browser.post(PAGE + "/handoff", json=data)
    browser.headers["X-CSRF-Token"] = r.json()["csrf_token"]
    assert r.json()["redirect_uri"] == SITE + PAGE
    used: list[str | None] = []

    async def exchange(
        store_id: uuid.UUID, code: str, redirect_uri: str | None = None
    ) -> WhatsAppCredential:
        used.append(redirect_uri)
        return WhatsAppCredential(
            store_id=store_id, key_version="test", wrapped_data_key=b"x", encrypted_payload=b"y"
        )

    async def token(db: AsyncSession, ref: uuid.UUID | None, store_id: uuid.UUID) -> str:
        return "user-token"

    async def waba(token: str) -> str:
        if len(granted) != 1:
            raise meta_client.MetaError()
        return granted[0]

    async def defer(db: AsyncSession, s: WhatsAppSignupSession, number: str | None) -> None:
        return None

    monkeypatch.setattr(sessions, "exchange", exchange)
    monkeypatch.setattr(provisioning, "token", token)
    monkeypatch.setattr(meta_client, "granted_waba", waba)
    monkeypatch.setattr(provisioning, "verify", defer)
    return r.json()["state"], used


async def test_same_tab_return(
    browser: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    state, used = await same_tab(browser, monkeypatch, ["123"])
    # A code planted by another browser's signup cannot be redeemed here.
    forged = await browser.post(PAGE + "/return", json={"code": "c", "state": "other"})
    assert forged.status_code == 403 and used == []
    r = await browser.post(PAGE + "/return", json={"code": "c", "state": state})
    assert r.status_code == 202 and r.json() == {"status": "processing"}
    assert used == [SITE + PAGE]
    row = await db.scalar(select(WhatsAppSignupSession))
    assert row and row.status == "processing" and row.meta_waba_id == "123" and row.credential_id
    # The code is single-use: a replay neither exchanges again nor reopens the session.
    again = await browser.post(PAGE + "/return", json={"code": "c", "state": state})
    assert again.status_code == 200 and used == [SITE + PAGE]


@pytest.mark.parametrize("granted", [[], ["1", "2"]])
async def test_same_tab_without_one_waba(
    browser: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch, granted: list[str]
) -> None:
    state, _ = await same_tab(browser, monkeypatch, granted)
    r = await browser.post(PAGE + "/return", json={"code": "c", "state": state})
    assert r.status_code == 422 and r.json()["error"]["code"] == "verification_failed"
    row = await db.scalar(select(WhatsAppSignupSession))
    assert row and row.status == "failed" and row.credential_id is None
    assert not await db.scalar(select(WhatsAppCredential))


async def test_granted_waba(monkeypatch: pytest.MonkeyPatch, signup_config: None) -> None:
    from src.bot.onboarding import meta_client

    monkeypatch.setenv("WHATSAPP_APP_SECRET", "test-only")
    get_settings.cache_clear()
    seen: list[dict[str, str] | None] = []
    reply: dict[str, object] = {}

    async def request(method: str, path: str, token: str | None = None, **kw: object) -> object:
        seen.append(kw.get("params"))  # type: ignore[arg-type]
        assert path == "debug_token" and token is None
        return reply

    monkeypatch.setattr(meta_client, "request", request)
    scope = {"scope": "whatsapp_business_management", "target_ids": ["77"]}
    other = {"scope": "business_management", "target_ids": ["9"]}
    reply["data"] = {"granular_scopes": [scope, other]}
    assert await meta_client.granted_waba("user-token") == "77"
    params = seen[0] or {}
    assert params["input_token"] == "user-token" and params["access_token"].endswith("|test-only")
    for scopes in ([other], [scope, {**scope, "target_ids": ["78"]}], None):
        reply["data"] = {"granular_scopes": scopes}
        with pytest.raises(meta_client.MetaError):
            await meta_client.granted_waba("user-token")
    get_settings.cache_clear()
