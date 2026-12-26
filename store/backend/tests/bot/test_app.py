import uuid
from collections.abc import AsyncIterator

import httpx
import pytest
from langgraph.checkpoint.memory import InMemorySaver
from pydantic import SecretStr
from sqlalchemy.ext.asyncio import AsyncSession

from src.main import app as backend_app
from src.shared.config import Settings, get_settings
from tests.bot.app_helpers import create_bot_test_app
from tests.bot.fake_retail import FakeRetail

pytestmark = pytest.mark.usefixtures("signup_config")

AUTH = {"Authorization": "Bearer secret-token"}


@pytest.fixture
async def client(store_id: uuid.UUID) -> AsyncIterator[httpx.AsyncClient]:
    backend = FakeRetail(store_id)
    settings = Settings(
        BOT_ENABLED=True,
        DATABASE_URL=get_settings().DATABASE_URL,
        BOT_INBOUND_TOKEN=SecretStr("secret-token"),
        BOT_POLL_SECONDS=3600,
    )
    app = create_bot_test_app(settings, backend, checkpointer=InMemorySaver())
    async with app.router.lifespan_context(app):
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://bot") as c:
            yield c


def body(store_id: uuid.UUID, **kw: object) -> dict[str, object]:
    return {"store_id": str(store_id), "phone": "+919800000001", "kind": "text", "text": "hi", **kw}


async def test_health_needs_no_auth() -> None:
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=backend_app), base_url="http://backend"
    ) as client:
        assert (await client.get("/health/live")).status_code == 200


async def test_message_returns_replies(client: httpx.AsyncClient, store_id: uuid.UUID) -> None:
    r = await client.post("/bot/messages", json=body(store_id), headers=AUTH)
    assert r.status_code == 200
    assert r.json()["replies"][0]["type"] == "Buttons"


async def test_wrong_or_missing_token_is_401_and_unknown_store_404(
    client: httpx.AsyncClient,
    store_id: uuid.UUID,
) -> None:
    assert (await client.post("/bot/messages", json=body(store_id))).status_code == 401
    bad = {"Authorization": "Bearer nope"}
    assert (await client.post("/bot/messages", json=body(store_id), headers=bad)).status_code == 401
    assert (
        await client.get(
            "/bot/pending", params={"store_id": str(store_id), "phone": "+919800000001"}
        )
    ).status_code == 401
    unknown = body(uuid.uuid4())
    assert (await client.post("/bot/messages", json=unknown, headers=AUTH)).status_code == 404


async def test_bad_phone_is_422(client: httpx.AsyncClient, store_id: uuid.UUID) -> None:
    r = await client.post("/bot/messages", json=body(store_id, phone="12345"), headers=AUTH)
    assert r.status_code == 422


async def test_pending_is_empty_when_nothing_waits(
    client: httpx.AsyncClient, store_id: uuid.UUID
) -> None:
    r = await client.get(
        "/bot/pending", params={"store_id": str(store_id), "phone": "+919800000001"}, headers=AUTH
    )
    assert r.json() == {"messages": []}


async def test_real_postgres_checkpointer_keeps_the_conversation(store_id: uuid.UUID) -> None:
    """The production path: AsyncPostgresSaver on a plain postgresql:// URL."""
    backend = FakeRetail(store_id)
    backend.add_product("Tata Salt", 2800)
    settings = Settings(
        BOT_ENABLED=True,
        DATABASE_URL=get_settings().DATABASE_URL,
        BOT_INBOUND_TOKEN=SecretStr("secret-token"),
        BOT_POLL_SECONDS=3600,
    )
    app = create_bot_test_app(settings, backend)  # no checkpointer: Postgres
    async with app.router.lifespan_context(app):
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(transport=transport, base_url="http://bot") as c:
            await c.post("/bot/messages", json=body(store_id), headers=AUTH)
            await c.post(
                "/bot/messages", json=body(store_id, kind="reply", id="order"), headers=AUTH
            )
            r = await c.post("/bot/messages", json=body(store_id, text="1 tata salt"), headers=AUTH)
    assert "Aapka cart" in r.json()["replies"][-1]["body"]


async def test_tapping_the_same_button_twice_answers_both_times(
    client: httpx.AsyncClient,
    store_id: uuid.UUID,
) -> None:
    await client.post("/bot/messages", json=body(store_id), headers=AUTH)
    first = await client.post(
        "/bot/messages", json=body(store_id, kind="reply", id="order"), headers=AUTH
    )
    second = await client.post(
        "/bot/messages", json=body(store_id, kind="reply", id="order"), headers=AUTH
    )
    assert first.status_code == 200 and second.status_code == 200
    assert first.json()["replies"] and second.json()["replies"]


async def test_a_repeated_message_id_is_ignored_and_runs_the_graph_once(
    client: httpx.AsyncClient,
    store_id: uuid.UUID,
    db: AsyncSession,
) -> None:
    from sqlalchemy import func, select

    from src.bot.models import BotChatMessage

    first = await client.post(
        "/bot/messages", json=body(store_id, message_id="wamid.A"), headers=AUTH
    )
    again = await client.post(
        "/bot/messages", json=body(store_id, message_id="wamid.A"), headers=AUTH
    )
    assert first.status_code == 200 and first.json()["replies"]
    assert again.status_code == 200 and again.json() == {"replies": []}
    rows = (
        await db.execute(
            select(BotChatMessage.direction, func.count()).group_by(BotChatMessage.direction)
        )
    ).all()
    assert dict(rows) == {"in": 1, "out": 1}
    stored = (
        await db.scalars(
            select(BotChatMessage.whatsapp_message_id).where(BotChatMessage.direction == "in")
        )
    ).all()
    assert stored == ["wamid.A"]


async def test_the_button_id_is_never_stored_as_a_message_id(
    client: httpx.AsyncClient,
    store_id: uuid.UUID,
    db: AsyncSession,
) -> None:
    from sqlalchemy import select

    from src.bot.models import BotChatMessage

    await client.post("/bot/messages", json=body(store_id, kind="reply", id="order"), headers=AUTH)
    stored = (
        await db.scalars(
            select(BotChatMessage.whatsapp_message_id).where(BotChatMessage.direction == "in")
        )
    ).all()
    assert stored == [None]


async def test_checkpointer_reconnects_after_its_connection_is_killed() -> None:
    """Cloud SQL restarts drop connections; the next turn must not fail for good."""
    from contextlib import AsyncExitStack

    from langchain_core.runnables import RunnableConfig
    from psycopg_pool import AsyncConnectionPool
    from sqlalchemy import text

    from src.bot.lifespan import open_checkpointer
    from src.shared.database import async_session_factory

    async with AsyncExitStack() as resources:
        saver = await open_checkpointer(resources, get_settings().DATABASE_URL, 2)
        pool = saver.conn
        assert isinstance(pool, AsyncConnectionPool)
        async with pool.connection() as conn:
            pid = conn.info.backend_pid
        async with async_session_factory() as db:
            assert await db.scalar(text("SELECT pg_terminate_backend(:pid)"), {"pid": pid})
        config: RunnableConfig = {
            "configurable": {"thread_id": "reconnect-test", "checkpoint_ns": ""}
        }
        assert await saver.aget_tuple(config) is None  # a fresh connection answered
