import asyncio
import contextlib
import hashlib
import hmac
import json
import uuid
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import httpx
import pytest
from langgraph.checkpoint.memory import InMemorySaver
from pydantic import SecretStr
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.models import BotChatMessage, BotConversation
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.provisioning import token as real_token
from src.bot.whatsapp import sender as sender_module
from src.bot.whatsapp.client import CloudApiClient, CloudApiError
from src.bot.whatsapp.sender import WhatsAppSender
from src.shared.config import Settings
from src.shared.database import async_session_factory
from tests.bot.app_helpers import create_bot_test_app
from tests.bot.conftest import connect, new_store
from tests.bot.fake_retail import FakeRetail

pytestmark = pytest.mark.usefixtures("wrapping_key", "signup_config")
PHONE_ID = "123456789"
APP_SECRET = "test-app-secret"
VERIFY_TOKEN = "test-verify-token"


@pytest.fixture
async def client(store_id: uuid.UUID, db: AsyncSession) -> AsyncIterator[httpx.AsyncClient]:
    settings = Settings(
        BOT_ENABLED=True,
        BOT_POLL_SECONDS=3600,
        WHATSAPP_APP_SECRET=SecretStr(APP_SECRET),
        WHATSAPP_VERIFY_TOKEN=SecretStr(VERIFY_TOKEN),
        WHATSAPP_SEND_SECONDS=3600,
    )
    app = create_bot_test_app(settings, FakeRetail(store_id), checkpointer=InMemorySaver())
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://bot"
        ) as http:
            await connect(db, store_id, PHONE_ID)
            yield http


def signed(payload: dict[str, object]) -> tuple[bytes, dict[str, str]]:
    raw = json.dumps(payload).encode()
    signature = hmac.new(APP_SECRET.encode(), raw, hashlib.sha256).hexdigest()
    return raw, {"X-Hub-Signature-256": f"sha256={signature}"}


def event(message: dict[str, object], *, phone_id: str = PHONE_ID) -> dict[str, object]:
    return {
        "object": "whatsapp_business_account",
        "entry": [
            {
                "changes": [
                    {
                        "value": {
                            "metadata": {"phone_number_id": phone_id},
                            "messages": [message],
                        }
                    }
                ]
            }
        ],
    }


async def test_verify_echoes_challenge_only_with_correct_token(client: httpx.AsyncClient) -> None:
    good = await client.get(
        "/whatsapp/webhook",
        params={
            "hub.mode": "subscribe",
            "hub.verify_token": VERIFY_TOKEN,
            "hub.challenge": "12345",
        },
    )
    assert good.status_code == 200
    assert good.text == "12345"
    bad = await client.get(
        "/whatsapp/webhook",
        params={
            "hub.mode": "subscribe",
            "hub.verify_token": "wrong",
            "hub.challenge": "12345",
        },
    )
    assert bad.status_code == 403


async def test_post_rejects_bad_signature_without_storing(
    client: httpx.AsyncClient, db: AsyncSession
) -> None:
    raw, _ = signed(
        event({"from": "919800000001", "id": "wamid.1", "type": "text", "text": {"body": "hi"}})
    )
    response = await client.post(
        "/whatsapp/webhook", content=raw, headers={"X-Hub-Signature-256": "sha256=bad"}
    )
    assert response.status_code == 401
    assert (await db.scalars(select(BotChatMessage))).all() == []


async def test_text_event_is_queued_once_on_redelivery(
    client: httpx.AsyncClient, db: AsyncSession
) -> None:
    raw, headers = signed(
        event(
            {
                "from": "919800000001",
                "id": "wamid.1",
                "type": "text",
                "text": {"body": "hi"},
            }
        )
    )
    first = await client.post("/whatsapp/webhook", content=raw, headers=headers)
    second = await client.post("/whatsapp/webhook", content=raw, headers=headers)
    assert first.status_code == second.status_code == 200
    assert first.json() == {"ok": True}
    rows = (await db.scalars(select(BotChatMessage).order_by(BotChatMessage.created_at))).all()
    assert [row.direction for row in rows] == ["in", "out"]
    assert rows[0].whatsapp_message_id == "wamid.1"
    assert rows[1].send_status == "pending"


async def test_button_reply_uses_button_id(client: httpx.AsyncClient, db: AsyncSession) -> None:
    raw, headers = signed(
        event(
            {
                "from": "919800000001",
                "id": "wamid.2",
                "type": "interactive",
                "interactive": {
                    "type": "button_reply",
                    "button_reply": {"id": "order", "title": "Order"},
                },
            }
        )
    )
    response = await client.post("/whatsapp/webhook", content=raw, headers=headers)
    assert response.status_code == 200
    incoming = await db.scalar(select(BotChatMessage).where(BotChatMessage.direction == "in"))
    assert incoming is not None and incoming.payload == {"kind": "reply", "id": "order"}


async def test_unknown_number_is_ignored(client: httpx.AsyncClient, db: AsyncSession) -> None:
    raw, headers = signed(
        event(
            {
                "from": "919800000001",
                "id": "wamid.3",
                "type": "text",
                "text": {"body": "hi"},
            },
            phone_id="unknown",
        )
    )
    assert (await client.post("/whatsapp/webhook", content=raw, headers=headers)).status_code == 200
    assert (await db.scalars(select(BotChatMessage))).all() == []


async def test_queued_greeting_is_sent_to_whatsapp(db: AsyncSession, store_id: uuid.UUID) -> None:
    await connect(db, store_id, PHONE_ID)
    sent: list[httpx.Request] = []

    def meta(request: httpx.Request) -> httpx.Response:
        sent.append(request)
        return httpx.Response(200, json={"messages": [{"id": "wamid.out.1"}]})

    settings = Settings(
        BOT_ENABLED=True,
        BOT_POLL_SECONDS=3600,
        WHATSAPP_APP_SECRET=SecretStr(APP_SECRET),
        WHATSAPP_VERIFY_TOKEN=SecretStr(VERIFY_TOKEN),
        WHATSAPP_SEND_SECONDS=3600,
    )
    app = create_bot_test_app(
        settings,
        FakeRetail(store_id),
        whatsapp_transport=httpx.MockTransport(meta),
        checkpointer=InMemorySaver(),
    )
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://bot"
        ) as http:
            raw, headers = signed(
                event(
                    {
                        "from": "919800000001",
                        "id": "wamid.4",
                        "type": "text",
                        "text": {"body": "hi"},
                    }
                )
            )
            assert (
                await http.post("/whatsapp/webhook", content=raw, headers=headers)
            ).status_code == 200
            assert await app.state.whatsapp_sender.run_once() == 1
            assert await app.state.whatsapp_sender.run_once() == 0
    assert len(sent) == 1
    assert sent[0].url.path == f"/v23.0/{PHONE_ID}/messages"
    assert sent[0].headers["authorization"] == "Bearer test-access-token"
    payload = json.loads(sent[0].content)
    assert payload["to"] == "919800000001"
    assert payload["type"] == "interactive"
    assert payload["interactive"]["type"] == "button"
    outgoing = await db.scalar(select(BotChatMessage).where(BotChatMessage.direction == "out"))
    assert outgoing is not None and outgoing.send_status == "sent"
    assert outgoing.whatsapp_message_id == "wamid.out.1"


async def test_sender_does_not_send_outside_customer_service_window(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    old = datetime.now(UTC) - timedelta(hours=25)
    cid = await connect(db, store_id, PHONE_ID)
    conv = BotConversation(store_id=store_id, customer_phone="+919800000001", last_message_at=old)
    db.add(conv)
    await db.flush()
    db.add(
        BotChatMessage(
            store_id=store_id,
            conversation_id=conv.id,
            whatsapp_connection_id=cid,
            direction="in",
            kind="text",
            body="hi",
            whatsapp_message_id="wamid.old",
            created_at=old,
        )
    )
    outgoing = BotChatMessage(
        store_id=store_id,
        conversation_id=conv.id,
        whatsapp_connection_id=cid,
        direction="out",
        kind="Text",
        body="Order update",
        payload={"type": "Text", "body": "Order update"},
        send_status="pending",
        created_at=datetime.now(UTC),
    )
    db.add(outgoing)
    await db.commit()

    requests: list[httpx.Request] = []

    def meta(request: httpx.Request) -> httpx.Response:
        requests.append(request)
        return httpx.Response(200, json={"messages": [{"id": "wamid.out"}]})

    client = CloudApiClient("v23.0", transport=httpx.MockTransport(meta))
    sender = WhatsAppSender(
        async_session_factory,
        client,
    )
    try:
        assert await sender.run_once() == 0
        await db.refresh(outgoing)
        assert outgoing.send_status == "failed"
        assert requests == []
    finally:
        await client.aclose()


async def test_meta_error_details_are_available_without_token_or_phone() -> None:
    secret = "test-secret-access-token"
    recipient = "919800000001"

    def meta(_: httpx.Request) -> httpx.Response:
        return httpx.Response(
            403,
            json={
                "error": {
                    "code": 200,
                    "error_subcode": 33,
                    "type": "OAuthException",
                    "message": f"No permission for {recipient} using {secret}",
                    "error_data": {"details": f"Recipient +{recipient} is unavailable"},
                }
            },
        )

    client = CloudApiClient("v23.0", transport=httpx.MockTransport(meta))
    try:
        with pytest.raises(CloudApiError) as caught:
            await client.send(
                PHONE_ID, {"messaging_product": "whatsapp", "to": recipient}, token=secret
            )
        error = caught.value
        assert error.status == 403
        assert error.code == 200
        assert error.subcode == 33
        assert error.kind == "OAuthException"
        assert "No permission" in error.message
        assert "unavailable" in error.details
        assert secret not in str(error)
        assert recipient not in str(error)
        assert secret not in error.message + error.details
        assert recipient not in error.message + error.details
    finally:
        await client.aclose()


async def test_sender_logs_sanitized_meta_error(
    db: AsyncSession, store_id: uuid.UUID, caplog: pytest.LogCaptureFixture
) -> None:
    cid = await connect(db, store_id, PHONE_ID)
    conv = BotConversation(
        store_id=store_id, customer_phone="+919800000001", last_message_at=datetime.now(UTC)
    )
    db.add(conv)
    await db.flush()
    db.add(
        BotChatMessage(
            store_id=store_id,
            conversation_id=conv.id,
            whatsapp_connection_id=cid,
            direction="in",
            kind="text",
            body="hi",
            whatsapp_message_id="wamid.new",
            created_at=datetime.now(UTC),
        )
    )
    outgoing = BotChatMessage(
        store_id=store_id,
        conversation_id=conv.id,
        whatsapp_connection_id=cid,
        direction="out",
        kind="Text",
        body="Hello",
        payload={"type": "Text", "body": "Hello"},
        send_status="pending",
        created_at=datetime.now(UTC),
    )
    db.add(outgoing)
    await db.commit()

    def meta(_: httpx.Request) -> httpx.Response:
        return httpx.Response(
            403,
            json={
                "error": {
                    "code": 131030,
                    "type": "OAuthException",
                    "message": "Recipient 919800000001 not in allowed list",
                }
            },
        )

    client = CloudApiClient("v23.0", transport=httpx.MockTransport(meta))
    sender = WhatsAppSender(
        async_session_factory,
        client,
    )
    try:
        assert await sender.run_once() == 0
        await db.refresh(outgoing)
        assert outgoing.send_status == "failed"
        assert "code=131030" in caplog.text
        assert "not in allowed list" in caplog.text
        assert "919800000001" not in caplog.text
        assert "secret-access-token" not in caplog.text
    finally:
        await client.aclose()


async def test_webhook_skips_invalid_phone(client: httpx.AsyncClient, db: AsyncSession) -> None:
    raw, headers = signed(
        event({"from": "12", "id": "wamid.bad", "type": "text", "text": {"body": "hi"}})
    )
    response = await client.post("/whatsapp/webhook", content=raw, headers=headers)
    assert response.status_code == 200
    assert (await db.scalars(select(BotConversation))).all() == []


async def test_bot_disabled_webhook_is_503(monkeypatch: pytest.MonkeyPatch) -> None:
    from src.main import app, settings

    monkeypatch.setattr(settings, "BOT_ENABLED", False)
    monkeypatch.setattr(settings, "WHATSAPP_APP_SECRET", SecretStr(APP_SECRET))
    monkeypatch.setattr(settings, "BOT_INBOUND_TOKEN", SecretStr("test-token"))
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://backend"
        ) as http:
            raw, headers = signed({})
            response = await http.post("/whatsapp/webhook", content=raw, headers=headers)
            assert response.status_code == 503
            auth = {"Authorization": "Bearer test-token"}
            data = {"store_id": str(uuid.uuid4()), "phone": "+919800000001"}
            response = await http.post("/bot/messages", json={**data, "kind": "text"}, headers=auth)
            assert response.status_code == 503
            response = await http.get("/bot/pending", params=data, headers=auth)
            assert response.status_code == 503


async def post_change(
    client: httpx.AsyncClient, field: str, value: dict[str, object], number: str = PHONE_ID
) -> None:
    raw, h = signed(
        {
            "object": "whatsapp_business_account",
            "entry": [
                {
                    "id": "waba",
                    "changes": [
                        {
                            "field": field,
                            "value": {"metadata": {"phone_number_id": number}, **value},
                        }
                    ],
                }
            ],
        }
    )
    assert (await client.post("/whatsapp/webhook", content=raw, headers=h)).status_code == 200


def greeting(mid: str) -> dict[str, object]:
    return {
        "messages": [{"from": "919800000001", "id": mid, "type": "text", "text": {"body": "hi"}}]
    }


async def test_runtime_routes_and_offboard(client: httpx.AsyncClient, db: AsyncSession) -> None:
    other = await new_store()
    cid = await connect(db, other, "second")
    await post_change(client, "messages", greeting("a"))
    await post_change(client, "messages", greeting("b"), "second")
    chats = (await db.scalars(select(BotConversation))).all()
    assert len(chats) == 2 and cid in {c.whatsapp_connection_id for c in chats}
    await post_change(
        client, "account_update", {"event": "PARTNER_REMOVED", "reason": "ACCOUNT_DISCONNECTED"}
    )
    assert set(await db.scalars(select(Connection.status))) == {"retired"}
    await post_change(client, "messages", greeting("c"))
    assert not await db.scalar(
        select(BotChatMessage).where(BotChatMessage.send_status == "pending")
    )
    assert not await db.scalar(
        select(BotChatMessage).where(BotChatMessage.whatsapp_message_id == "c")
    )


async def test_delivery_only_once_and_sync_discard(
    client: httpx.AsyncClient, db: AsyncSession
) -> None:
    for field in ("history", "smb_app_state_sync"):
        await post_change(client, field, greeting("ignore"))
    assert not await db.scalar(select(BotChatMessage))
    await post_change(client, "messages", greeting("a"))
    out = await db.scalar(select(BotChatMessage).where(BotChatMessage.direction == "out"))
    assert out and out.whatsapp_connection_id
    out.whatsapp_message_id = "sent"
    out.send_status = "sent"
    await db.commit()
    for state in ("read", "delivered", "delivered"):
        await post_change(client, "messages", {"statuses": [{"id": "sent", "status": state}]})
        stamp = await db.scalar(select(Connection.first_reply_verified_at))
        if state == "read":
            assert stamp is None
        elif "verified" not in locals():
            assert stamp
            verified = stamp
        else:
            assert verified == stamp


async def test_playground_never_claims_whatsapp(
    client: httpx.AsyncClient, db: AsyncSession, store_id: uuid.UUID
) -> None:
    from src.bot.conversations import take_pending

    await post_change(client, "messages", greeting("new"))
    assert await take_pending(db, store_id=store_id, phone="+919800000001") == []


@pytest.mark.parametrize("code", [0, 190, 131042, 133010, 131047, None])
async def test_inactive_batch_and_send_errors(
    client: httpx.AsyncClient, db: AsyncSession, store_id: uuid.UUID, code: int | None
) -> None:
    route = await db.scalar(select(Connection))
    assert route
    route.status = "retired"
    conv = BotConversation(
        store_id=store_id, customer_phone="+919800000001", whatsapp_connection_id=route.id
    )
    db.add(conv)
    await db.flush()
    for _ in range(60):
        db.add(
            BotChatMessage(
                store_id=store_id,
                conversation_id=conv.id,
                direction="out",
                send_status="pending",
                body="old",
                kind="Text",
                whatsapp_connection_id=route.id,
            )
        )
    await db.commit()
    cid = await connect(db, store_id, "new", "new-token")
    await post_change(client, "messages", greeting("new"), "new")

    def meta(r: httpx.Request) -> httpx.Response:
        assert (
            r.url.path.endswith("/new/messages")
            and r.headers["authorization"] == "Bearer new-token"
        )
        if code is not None:
            return httpx.Response(400, json={"error": {"code": code}})
        return httpx.Response(200, json={"messages": [{"id": "wamid.success"}]})

    cloud = CloudApiClient("v23.0", transport=httpx.MockTransport(meta))
    try:
        assert await WhatsAppSender(async_session_factory, cloud).run_once() == int(code is None)
    finally:
        await cloud.aclose()
    assert set(
        await db.scalars(select(BotChatMessage.failure_reason).where(BotChatMessage.body == "old"))
    ) == {"connection_retired"}
    current = await db.get(Connection, cid)
    assert current and current.status == ("active" if code in (None, 131047) else "needs_attention")
    msg = await db.scalar(
        select(BotChatMessage).where(
            BotChatMessage.whatsapp_connection_id == cid, BotChatMessage.direction == "out"
        )
    )
    assert msg and msg.send_status == ("sent" if code is None else "failed")
    if code == 131047:
        assert msg.failure_reason == "outside_24h_window"
    elif code is not None:
        assert current.last_error_code == str(code)


async def test_echo_pauses_only_that_chat(client: httpx.AsyncClient, db: AsyncSession) -> None:
    echo = {"to": "919800000001", "id": "echo", "type": "text", "text": {"body": "Owner"}}

    async def send_echo(**changes: str) -> None:
        await post_change(client, "smb_message_echoes", {"message_echoes": [{**echo, **changes}]})

    await post_change(client, "smb_message_echoes", {"message_echoes": [echo]}, "unknown")
    assert not await db.scalar(select(BotConversation))
    await send_echo()
    chat = await db.scalar(select(BotConversation))
    assert chat and chat.bot_paused_until
    first = chat.bot_paused_until
    await send_echo()
    await db.refresh(chat)
    assert chat.bot_paused_until == first
    await post_change(client, "messages", greeting("during"))
    await send_echo(id="second")
    await db.refresh(chat)
    assert chat.bot_paused_until and chat.bot_paused_until > first
    await send_echo(id="edit", type="edit")
    await send_echo(id="revoke", type="revoke")
    assert list(
        await db.scalars(select(BotChatMessage.author).order_by(BotChatMessage.created_at))
    ) == ["owner", "customer", "owner"]
    chat.bot_paused_until = datetime.now(UTC) - timedelta(seconds=1)
    await db.commit()
    await post_change(client, "messages", greeting("after"))
    assert list(
        await db.scalars(select(BotChatMessage.author).order_by(BotChatMessage.created_at))
    ) == ["owner", "customer", "owner", "customer", "bot"]


async def test_revocation_fails_rows_beyond_batch(db: AsyncSession, store_id: uuid.UUID) -> None:
    cid = await connect(db, store_id, "live")
    conv = BotConversation(
        store_id=store_id, customer_phone="+919800000001", whatsapp_connection_id=cid
    )
    db.add(conv)
    await db.flush()
    for i in range(56):
        db.add(
            BotChatMessage(
                store_id=store_id,
                conversation_id=conv.id,
                whatsapp_connection_id=cid,
                direction="out" if i else "in",
                kind="text",
                body="hi",
                send_status="pending" if i else None,
            )
        )
    await db.commit()

    def revoked(request: httpx.Request) -> httpx.Response:
        return httpx.Response(401, json={"error": {"code": 190}})

    cloud = CloudApiClient("v23.0", transport=httpx.MockTransport(revoked))
    try:
        assert await WhatsAppSender(async_session_factory, cloud).run_once() == 0
    finally:
        await cloud.aclose()
    assert not await db.scalar(
        select(BotChatMessage.id).where(BotChatMessage.send_status == "pending")
    )


def hi(wamid: str, body: str = "hi") -> dict[str, object]:
    return {"from": "919800000001", "id": wamid, "type": "text", "text": {"body": body}}


def send_settings() -> Settings:
    return Settings(
        BOT_ENABLED=True,
        BOT_POLL_SECONDS=3600,
        WHATSAPP_APP_SECRET=SecretStr(APP_SECRET),
        WHATSAPP_VERIFY_TOKEN=SecretStr(VERIFY_TOKEN),
        WHATSAPP_SEND_SECONDS=3600,  # only a wake can send within the test
    )


async def test_a_reply_is_sent_as_soon_as_it_is_queued(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    await connect(db, store_id, PHONE_ID)
    sent: list[httpx.Request] = []

    def meta(request: httpx.Request) -> httpx.Response:
        sent.append(request)
        return httpx.Response(200, json={"messages": [{"id": f"wamid.out.{len(sent)}"}]})

    app = create_bot_test_app(
        send_settings(),
        FakeRetail(store_id),
        whatsapp_transport=httpx.MockTransport(meta),
        checkpointer=InMemorySaver(),
        wake_sender=True,
    )
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://bot"
        ) as http:
            raw, headers = signed(event(hi("wamid.w1")))
            assert (
                await http.post("/whatsapp/webhook", content=raw, headers=headers)
            ).status_code == 200
            for _ in range(100):  # the poll is an hour away: only the wake can send it
                if sent:
                    break
                await asyncio.sleep(0.02)
    assert len(sent) == 1
    db.expire_all()
    outgoing = await db.scalar(select(BotChatMessage).where(BotChatMessage.direction == "out"))
    assert outgoing is not None and outgoing.send_status == "sent"


async def test_the_sender_runs_a_pass_when_woken(monkeypatch: pytest.MonkeyPatch) -> None:
    sender = WhatsAppSender(async_session_factory, CloudApiClient("v23.0"), interval=3600)
    ran = asyncio.Event()

    async def run_once() -> int:
        ran.set()
        return 0

    monkeypatch.setattr(sender, "run_once", run_once)
    loop = asyncio.create_task(sender.run_forever())
    try:
        sender.wake()
        await asyncio.wait_for(ran.wait(), 2)
    finally:
        loop.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await loop


async def test_replies_to_one_chat_read_its_token_once(
    db: AsyncSession, store_id: uuid.UUID, monkeypatch: pytest.MonkeyPatch
) -> None:
    await connect(db, store_id, PHONE_ID)
    sent: list[dict[str, object]] = []
    reads: list[str] = []

    def meta(request: httpx.Request) -> httpx.Response:
        sent.append(json.loads(request.content))
        return httpx.Response(200, json={"messages": [{"id": f"wamid.out.{len(sent)}"}]})

    async def counting_token(*args: object, **kwargs: object) -> str:
        reads.append("token")
        return await real_token(*args, **kwargs)  # type: ignore[arg-type]

    monkeypatch.setattr(sender_module, "token", counting_token)
    app = create_bot_test_app(
        send_settings(),
        FakeRetail(store_id),
        whatsapp_transport=httpx.MockTransport(meta),
        checkpointer=InMemorySaver(),
    )
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://bot"
        ) as http:
            for wamid in ("wamid.c1", "wamid.c2"):
                raw, headers = signed(event(hi(wamid)))
                await http.post("/whatsapp/webhook", content=raw, headers=headers)
            assert await app.state.whatsapp_sender.run_once() == 2
    assert reads == ["token"]  # the second reply reused the first one's
    assert [m["to"] for m in sent] == ["919800000001", "919800000001"]
