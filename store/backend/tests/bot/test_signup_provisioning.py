import base64
import json
import logging
import uuid
from datetime import timedelta

import httpx
import pytest
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.onboarding import meta_client
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.models import WhatsAppCredential, WhatsAppSignupSession
from src.shared.config import get_settings
from src.shared.models import utc_now
from tests.bot.test_signup_sessions import PAGE, ROOT, redeem, start
from tests.bot.test_signup_sessions import browser as browser
from tests.conftest import FakePushSender
from tests.orders_flow import store

PUSH_TOKEN = "/api/v1/devices/push-token"


class Meta:
    def __init__(self) -> None:
        self.ids = ["101"]
        self.syncs: list[str] = []
        self.error = 0
        self.subscribed = False
        self.exchanges = 0
        self.biz = True
        self.failure = ""

    def __call__(self, r: httpx.Request) -> httpx.Response:
        path = r.url.path
        if path.endswith("/oauth/access_token"):
            assert (
                r.method == "GET"
                and r.url.params["client_secret"] == "test-only"
                and r.url.params["code"] == "private-code"
            )
            self.exchanges += 1
            if self.failure == "exchange":
                raise httpx.ConnectError(str(r.url))
            return httpx.Response(200, json={"access_token": "private-token"})
        assert r.headers["authorization"] == "Bearer private-token"
        if path.endswith("/phone_numbers"):
            if "/forged/" in path:
                return httpx.Response(403, json={"error": {"code": 190}})
            return httpx.Response(
                200,
                json={
                    "data": [
                        {
                            "id": i,
                            "display_phone_number": "+91 " + i,
                            "verified_name": "Shop",
                            "is_on_biz_app": self.biz,
                            "platform_type": "CLOUD_API",
                        }
                        for i in self.ids
                    ]
                },
            )
        if path.endswith("/subscribed_apps"):
            if r.method == "GET":
                return httpx.Response(
                    200,
                    json={
                        "data": [{"whatsapp_business_api_data": {"id": "app"}}]
                        if self.subscribed
                        else []
                    },
                )
            self.subscribed = r.method == "POST"
        else:
            assert path.endswith("/smb_app_data")
            self.syncs.append(json.loads(r.content)["sync_type"])
            if self.error:
                return httpx.Response(400, json={"error": {"code": self.error}})
        return httpx.Response(200, json={"success": True})


@pytest.fixture
def meta(browser: httpx.AsyncClient, monkeypatch: pytest.MonkeyPatch) -> Meta:
    monkeypatch.setenv("META_APP_ID", "app")
    monkeypatch.setenv(
        "WHATSAPP_KEK_KEYS",
        json.dumps({v: base64.b64encode(v.encode() * 32).decode() for v in "ab"}),
    )
    monkeypatch.setenv("WHATSAPP_KEK_CURRENT", "a")
    get_settings.cache_clear()
    fake = Meta()
    monkeypatch.setattr(meta_client, "transport", lambda: httpx.MockTransport(fake))
    return fake


async def signup(c: httpx.AsyncClient, h: dict[str, str], waba: str = "123") -> httpx.Response:
    await redeem(c, await start(c, h))
    assert (await c.post(PAGE + "/code", json={"code": "private-code"})).status_code == 200
    return await c.post(PAGE + "/complete", json={"waba_id": waba})


async def test_secret_safe_failure(
    meta: Meta, browser: httpx.AsyncClient, caplog: pytest.LogCaptureFixture
) -> None:
    _, h = await store(browser)
    await redeem(browser, await start(browser, h))
    meta.failure = "exchange"
    with caplog.at_level(logging.DEBUG):
        r = await browser.post(PAGE + "/code", json={"code": "private-code"})
    assert r.status_code == 502 and meta.exchanges == 1
    for secret in ["test-only", "private-code", "graph.facebook.com", "client_secret"]:
        assert secret not in caplog.text + r.text


async def test_connected_push_to_owner(
    meta: Meta, browser: httpx.AsyncClient, fake_push_sender: FakePushSender
) -> None:
    sid, h = await store(browser)
    device = {"device_id": str(uuid.uuid4()), "fcm_token": "tok-owner", "language": "hi"}
    assert (await browser.put(PUSH_TOKEN, headers=h, json=device)).status_code == 204
    r = await signup(browser, h)
    assert r.status_code == 202, r.text
    [m] = fake_push_sender.sent
    assert m.token == "tok-owner" and m.title == "WhatsApp जुड़ गया"
    assert m.body == "+91 101 अब Maneeo से जुड़ गया है।"
    assert m.data == {"type": "whatsapp_connected", "store_id": sid}


async def test_connected_push_failure_keeps_connection(
    meta: Meta, browser: httpx.AsyncClient, db: AsyncSession, fake_push_sender: FakePushSender
) -> None:
    _, h = await store(browser)
    device = {"device_id": str(uuid.uuid4()), "fcm_token": "tok-owner"}
    assert (await browser.put(PUSH_TOKEN, headers=h, json=device)).status_code == 204
    fake_push_sender.raises = RuntimeError("fcm down")
    assert (await signup(browser, h)).status_code == 202
    c = await db.scalar(select(Connection))
    assert c and c.status == "active"


def test_vault(meta: Meta) -> None:
    from src.bot.onboarding import credentials as vault

    c = vault.seal(uuid.uuid4(), "private-token")
    assert b"private-token" not in c.encrypted_payload
    get_settings().WHATSAPP_KEK_CURRENT = "b"
    assert vault.open_token(c) == "private-token"
    vault.rewrap(c)
    assert c.key_version == "b" and vault.open_token(c) == "private-token"
    c.store_id = uuid.uuid4()
    with pytest.raises(ValueError, match="credential"):
        vault.open_token(c)


async def test_picker_replay_and_reauthorization(
    meta: Meta, browser: httpx.AsyncClient, db: AsyncSession
) -> None:
    _, h = await store(browser)
    meta.ids.append("102")
    r = await signup(browser, h)
    assert r.json()["status"] == "choose_number"
    assert (
        await browser.post(PAGE + "/select", json={"phone_number_id": "999"})
    ).status_code == 409
    assert (
        await browser.post(PAGE + "/select", json={"phone_number_id": "101"})
    ).status_code == 202
    assert (await browser.post(PAGE + "/complete", json={"waba_id": "123"})).json()[
        "status"
    ] == "completed"
    assert (await browser.post(PAGE + "/code", json={"code": "replay"})).status_code == 200
    assert meta.exchanges == 1
    meta.ids = ["101"]
    assert (await signup(browser, h)).status_code == 202
    meta.ids = ["102"]
    assert (await signup(browser, h)).status_code == 409
    assert meta.syncs == ["smb_app_state_sync", "history"]
    assert await db.scalar(select(func.count()).select_from(WhatsAppCredential)) == 1
    assert (await db.scalars(select(Connection.status))).all() == ["active"]


@pytest.mark.parametrize("scenario", ["forged", "empty", "nonbiz", "cancel", "expired"])
async def test_unlinked_deleted(
    meta: Meta, browser: httpx.AsyncClient, db: AsyncSession, scenario: str
) -> None:
    from src.bot.onboarding.provisioning import sweep

    _, h = await store(browser)
    if scenario in ("cancel", "expired"):
        await redeem(browser, await start(browser, h))
        await browser.post(PAGE + "/code", json={"code": "private-code"})
        if scenario == "cancel":
            await browser.post(PAGE + "/cancel", json={})
        else:
            session = await db.scalar(select(WhatsAppSignupSession))
            assert session
            session.created_at = utc_now() - timedelta(hours=2)
            session.expires_at = utc_now() - timedelta(hours=1)
            await db.commit()
            await sweep()
    else:
        meta.biz = scenario != "nonbiz"
        if scenario == "empty":
            meta.ids = []
        assert (
            await signup(browser, h, "forged" if scenario == "forged" else "123")
        ).status_code >= 400
    assert await db.scalar(select(WhatsAppCredential)) is None


@pytest.mark.parametrize(
    "error,expected",
    [(2593107, "active"), (2593108, "retired"), (190, "needs_attention"), (999, "needs_attention")],
)
async def test_steps_retry_and_deadline(
    meta: Meta, browser: httpx.AsyncClient, db: AsyncSession, error: int, expected: str
) -> None:
    from src.bot.onboarding.provisioning import sweep

    _, h = await store(browser)
    meta.error = error
    await signup(browser, h)
    c = await db.scalar(select(Connection))
    assert c and c.status == expected
    if error == 190:
        assert (await browser.get(ROOT, headers=h)).json()["next_action"] == "reauthorize"
    if error == 999:
        assert c.provisioning_step == "subscribed"
        meta.error = 0
        h["Idempotency-Key"] = str(uuid.uuid4())
        assert (
            await browser.post(f"{ROOT}/connections/{c.id}/retry", headers=h, json={})
        ).status_code == 202
        await db.refresh(c)
        assert c.status == "active"
        c.status = "provisioning"
        c.provisioning_step = "verified"
        c.last_progress_at = utc_now() - timedelta(minutes=16)
        await db.commit()
        await sweep()
        await db.refresh(c)
        assert c.status == "needs_attention"
        c.provisioning_deadline = utc_now() - timedelta(seconds=1)
        await db.commit()
        await sweep()
        await db.refresh(c)
        assert c.status == "retired" and c.credential_ref is None
        assert not meta.subscribed


@pytest.mark.parametrize("step", ["subscribed", "synced"])
async def test_restart(meta: Meta, browser: httpx.AsyncClient, db: AsyncSession, step: str) -> None:
    _, h = await store(browser)
    await signup(browser, h)
    route = await db.scalar(select(Connection))
    assert route
    route.status = "provisioning"
    route.provisioning_step = step
    before = utc_now() - timedelta(minutes=10)
    route.last_progress_at = before
    await db.commit()
    meta.syncs.clear()
    h["Idempotency-Key"] = str(uuid.uuid4())
    url = f"{ROOT}/connections/{route.id}/retry"
    for _ in range(2):
        assert (await browser.post(url, headers=h, json={})).status_code == 202
    await db.refresh(route)
    assert route.status == "active" and route.last_progress_at > before
    assert meta.syncs == (["smb_app_state_sync", "history"] if step == "subscribed" else [])


async def test_waba_first_crash_during_listing(
    meta: Meta, browser: httpx.AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    _, h = await store(browser)
    await redeem(browser, await start(browser, h))
    assert (await browser.post(PAGE + "/complete", json={"waba_id": "123"})).status_code == 202

    class Interrupted(Exception):
        pass

    async def interrupt(waba: str, token: str) -> None:
        raise Interrupted()

    with monkeypatch.context() as scoped:
        scoped.setattr(meta_client, "numbers", interrupt)
        with pytest.raises(Interrupted):
            await browser.post(PAGE + "/code", json={"code": "private-code"})
    assert await db.scalar(select(WhatsAppSignupSession.credential_id)) is not None
    assert (await browser.post(PAGE + "/code", json={"code": "private-code"})).status_code == 200
    assert meta.exchanges == 1
    assert await db.scalar(select(Connection.status)) == "active"


async def test_disabled_signup(browser: httpx.AsyncClient, monkeypatch: pytest.MonkeyPatch) -> None:
    _, h = await store(browser)
    monkeypatch.setattr(get_settings(), "BOT_ENABLED", False)
    h["Idempotency-Key"] = str(uuid.uuid4())
    assert (await browser.post(ROOT + "/signup-sessions", headers=h, json={})).status_code == 503


@pytest.mark.parametrize("field", ["id", "display_phone_number", "is_on_biz_app", "platform_type"])
async def test_incomplete_number(
    meta: Meta,
    browser: httpx.AsyncClient,
    db: AsyncSession,
    monkeypatch: pytest.MonkeyPatch,
    field: str,
) -> None:
    """A partial Graph response cannot create an unusable route."""

    async def incomplete(waba: str, token: str) -> list[dict[str, object]]:
        row: dict[str, object] = {
            "id": "101",
            "display_phone_number": "+91 101",
            "is_on_biz_app": True,
            "platform_type": "CLOUD_API",
        }
        del row[field]
        return [row]

    monkeypatch.setattr(meta_client, "numbers", incomplete)
    _, h = await store(browser)
    response = await signup(browser, h)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "no_business_app_number"
    assert not await db.scalar(select(Connection))
    assert not await db.scalar(select(WhatsAppCredential))


async def test_sweep_shared_waba(meta: Meta, browser: httpx.AsyncClient, db: AsyncSession) -> None:
    """Retiring one expired number must preserve its sibling's subscription."""
    from src.bot.onboarding.provisioning import sweep

    _, h = await store(browser)
    await signup(browser, h)
    _, other = await store(browser)
    meta.ids = ["102"]
    meta.error = 999
    await signup(browser, other)
    route = await db.scalar(select(Connection).where(Connection.meta_phone_number_id == "102"))
    assert route
    route.provisioning_deadline = utc_now() - timedelta(seconds=1)
    await db.commit()
    await sweep()
    await db.refresh(route)
    assert route.status == "retired" and meta.subscribed
