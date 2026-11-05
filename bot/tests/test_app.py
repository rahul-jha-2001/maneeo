import uuid
from collections.abc import AsyncIterator

import httpx
import pytest
from langgraph.checkpoint.memory import InMemorySaver
from pydantic import SecretStr

from maneeo_bot.app import create_app
from maneeo_bot.config import BotSettings
from tests.conftest import TEST_URL
from tests.fake_backend import FakeBackend

STORE = uuid.uuid4()
AUTH = {"Authorization": "Bearer secret-token"}


@pytest.fixture
async def client(db) -> AsyncIterator[httpx.AsyncClient]:  # type: ignore[no-untyped-def]
    backend = FakeBackend(STORE)
    settings = BotSettings(
        BOT_DATABASE_URL=TEST_URL,
        MANEEO_BOT_KEYS=SecretStr("k1"),
        BOT_INBOUND_TOKEN=SecretStr("secret-token"),
        BOT_POLL_SECONDS=3600,
    )
    app = create_app(settings, transport=backend.transport(), checkpointer=InMemorySaver())
    async with app.router.lifespan_context(app):
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://bot") as c:
            yield c


def body(**kw: object) -> dict[str, object]:
    return {"store_id": str(STORE), "phone": "+919800000001", "kind": "text", "text": "hi", **kw}


async def test_health_needs_no_auth(client: httpx.AsyncClient) -> None:
    assert (await client.get("/health")).json() == {"ok": True}


async def test_message_returns_replies(client: httpx.AsyncClient) -> None:
    r = await client.post("/messages", json=body(), headers=AUTH)
    assert r.status_code == 200
    assert r.json()["replies"][0]["type"] == "Buttons"


async def test_wrong_or_missing_token_is_401_and_unknown_store_404(
    client: httpx.AsyncClient,
) -> None:
    assert (await client.post("/messages", json=body())).status_code == 401
    bad = {"Authorization": "Bearer nope"}
    assert (await client.post("/messages", json=body(), headers=bad)).status_code == 401
    assert (
        await client.get("/pending", params={"store_id": str(STORE), "phone": "+919800000001"})
    ).status_code == 401
    unknown = body(store_id=str(uuid.uuid4()))
    assert (await client.post("/messages", json=unknown, headers=AUTH)).status_code == 404


async def test_bad_phone_is_422(client: httpx.AsyncClient) -> None:
    r = await client.post("/messages", json=body(phone="12345"), headers=AUTH)
    assert r.status_code == 422


async def test_pending_is_empty_when_nothing_waits(client: httpx.AsyncClient) -> None:
    r = await client.get(
        "/pending", params={"store_id": str(STORE), "phone": "+919800000001"}, headers=AUTH
    )
    assert r.json() == {"messages": []}


async def test_real_postgres_checkpointer_keeps_the_conversation(db) -> None:  # type: ignore[no-untyped-def]
    """The production path: AsyncPostgresSaver on a plain postgresql:// URL."""
    backend = FakeBackend(STORE)
    backend.add_product("Tata Salt", 2800)
    settings = BotSettings(
        BOT_DATABASE_URL=TEST_URL,
        MANEEO_BOT_KEYS=SecretStr("k1"),
        BOT_INBOUND_TOKEN=SecretStr("secret-token"),
        BOT_POLL_SECONDS=3600,
    )
    app = create_app(settings, transport=backend.transport())  # no checkpointer: Postgres
    async with app.router.lifespan_context(app):
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://bot") as c:
            await c.post("/messages", json=body(), headers=AUTH)
            await c.post("/messages", json=body(kind="reply", id="order"), headers=AUTH)
            r = await c.post("/messages", json=body(text="1 tata salt"), headers=AUTH)
    assert "Aapka cart" in r.json()["replies"][-1]["body"]


async def test_tapping_the_same_button_twice_answers_both_times(
    client: httpx.AsyncClient,
) -> None:
    await client.post("/messages", json=body(), headers=AUTH)
    first = await client.post("/messages", json=body(kind="reply", id="order"), headers=AUTH)
    second = await client.post("/messages", json=body(kind="reply", id="order"), headers=AUTH)
    assert first.status_code == 200 and second.status_code == 200
    assert first.json()["replies"] and second.json()["replies"]


async def test_a_repeated_message_id_is_ignored_and_runs_the_graph_once(
    client: httpx.AsyncClient,
    db,  # type: ignore[no-untyped-def]
) -> None:
    from sqlalchemy import func, select

    from maneeo_bot.models import ChatMessage

    first = await client.post("/messages", json=body(message_id="wamid.A"), headers=AUTH)
    again = await client.post("/messages", json=body(message_id="wamid.A"), headers=AUTH)
    assert first.status_code == 200 and first.json()["replies"]
    assert again.status_code == 200 and again.json() == {"replies": []}
    rows = (
        await db.execute(
            select(ChatMessage.direction, func.count()).group_by(ChatMessage.direction)
        )
    ).all()
    assert dict(rows) == {"in": 1, "out": 1}
    stored = (
        await db.scalars(
            select(ChatMessage.whatsapp_message_id).where(ChatMessage.direction == "in")
        )
    ).all()
    assert stored == ["wamid.A"]


async def test_the_button_id_is_never_stored_as_a_message_id(
    client: httpx.AsyncClient,
    db,  # type: ignore[no-untyped-def]
) -> None:
    from sqlalchemy import select

    from maneeo_bot.models import ChatMessage

    await client.post("/messages", json=body(kind="reply", id="order"), headers=AUTH)
    stored = (
        await db.scalars(
            select(ChatMessage.whatsapp_message_id).where(ChatMessage.direction == "in")
        )
    ).all()
    assert stored == [None]
