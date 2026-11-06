import uuid
from datetime import UTC, datetime, timedelta

from langgraph.checkpoint.memory import InMemorySaver
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from maneeo_bot.agent.messages import Buttons, Text
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming
from maneeo_bot.models import ChatMessage, Conversation
from maneeo_bot.service import BotService, StoreRegistry
from tests.fake_backend import FakeBackend

STORE = uuid.uuid4()
PHONE = "+919800000001"


class Clock:
    def __init__(self) -> None:
        self.now = datetime(2026, 11, 4, 10, tzinfo=UTC)

    def __call__(self) -> datetime:
        return self.now


async def make(db: AsyncSession, backend: FakeBackend, clock: Clock) -> BotService:
    registry = await StoreRegistry.from_keys(["k1"], "http://backend", backend.transport())
    return BotService(
        registry,
        AgentRunner(InMemorySaver()),
        async_sessionmaker(db.bind, expire_on_commit=False),
        clock=clock,
    )


async def test_message_is_answered_and_both_directions_are_stored(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    service = await make(db, backend, Clock())
    out = await service.handle(STORE, PHONE, Incoming("text", "hi"))
    assert isinstance(out[0], Buttons)
    rows = (await db.scalars(select(ChatMessage).order_by(ChatMessage.created_at))).all()
    assert [(r.direction, r.send_status) for r in rows] == [("in", None), ("out", "sent")]


async def test_backend_down_gets_a_sorry_and_the_message_is_kept(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    service = await make(db, backend, Clock())
    backend.down = True
    out = await service.handle(STORE, PHONE, Incoming("text", "hi"))
    assert out == [Text("Abhi system mein dikkat hai, thodi der baad try karein")]
    rows = (await db.scalars(select(ChatMessage).where(ChatMessage.direction == "in"))).all()
    assert len(rows) == 1


async def test_after_24h_the_conversation_starts_fresh(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    backend.add_product("Tata Salt", 2800)
    clock = Clock()
    service = await make(db, backend, clock)
    await service.handle(STORE, PHONE, Incoming("text", "hi"))
    await service.handle(STORE, PHONE, Incoming("reply", id="order"))
    out = await service.handle(STORE, PHONE, Incoming("text", "1 tata salt"))
    assert "Aapka cart" in out[-1].body  # type: ignore[union-attr]
    clock.now += timedelta(hours=25)
    out = await service.handle(STORE, PHONE, Incoming("text", "hi"))
    assert isinstance(out[0], Buttons) and "Aapka cart" not in out[0].body
    conv = (await db.scalars(select(Conversation))).one()
    assert conv.thread_seq == 2


async def test_unknown_store_raises(db: AsyncSession) -> None:
    import pytest

    from maneeo_bot.service import UnknownStore

    service = await make(db, FakeBackend(STORE), Clock())
    with pytest.raises(UnknownStore):
        await service.handle(uuid.uuid4(), PHONE, Incoming("text", "hi"))


async def test_each_parse_is_stored_with_its_message(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    backend.add_product("Tata Salt", 2800)
    service = await make(db, backend, Clock())
    await service.handle(STORE, PHONE, Incoming("text", "hi"))
    await service.handle(STORE, PHONE, Incoming("reply", id="order"))
    await service.handle(STORE, PHONE, Incoming("text", "1 tata salt"))
    rows = (
        await db.scalars(
            select(ChatMessage)
            .where(ChatMessage.direction == "in")
            .order_by(ChatMessage.created_at)
        )
    ).all()
    tap, typed = rows[1], rows[2]
    assert tap.parse is None  # a tap is never parsed
    [parse] = typed.parse
    assert parse["source"] == "plain" and parse["text"] == "1 tata salt"
    assert parse["items"] == [
        {
            "text": "tata salt",
            "quantity": "1",
            "unit": None,
            "action": "add",
            "line": None,
            "product_id": None,
            "option_id": None,
            "matches": [],
        }
    ]
    assert isinstance(parse["ms"], int)
