import asyncio
import uuid
from datetime import UTC, datetime, timedelta

import pytest
from langgraph.checkpoint.memory import InMemorySaver
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from src.bot.agent.messages import Buttons, Text
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming
from src.bot.errors import UnknownStore
from src.bot.models import BotChatMessage, BotConversation
from src.bot.retail.local import LocalRetailAdapter
from src.bot.retail.port import RetailRefused
from src.bot.retail.schemas import BotCustomer
from src.bot.service import BACKEND_DOWN, BotService, StoreRegistry
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from src.stores.models import Store
from tests.bot.fake_retail import FakeRetail, plain_understand
from tests.conftest import FakePushSender
from tests.orders_flow import api, store

PHONE = "+919800000001"


class Clock:
    def __init__(self) -> None:
        self.now = datetime(2026, 11, 4, 10, tzinfo=UTC)

    def __call__(self) -> datetime:
        return self.now


def make(backend: FakeRetail, clock: Clock) -> BotService:
    registry = StoreRegistry({backend.store_id: (backend.name, backend)})
    return BotService(
        registry,
        AgentRunner(InMemorySaver()),
        async_session_factory,
        plain_understand,
        clock=clock,
    )


async def test_message_is_answered_and_both_directions_are_stored(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    backend = FakeRetail(store_id)
    service = make(backend, Clock())
    out = await service.handle(store_id, PHONE, Incoming("text", "hi"))
    assert isinstance(out[0], Buttons)
    rows = (await db.scalars(select(BotChatMessage).order_by(BotChatMessage.created_at))).all()
    assert [(r.direction, r.send_status) for r in rows] == [("in", None), ("out", "sent")]


async def test_backend_down_reply_is_recorded(db: AsyncSession, store_id: uuid.UUID) -> None:
    backend = FakeRetail(store_id)
    service = make(backend, Clock())
    backend.down = True
    out = await service.handle(store_id, PHONE, Incoming("text", "hi"))
    assert out == [Text(BACKEND_DOWN)]
    rows = (await db.scalars(select(BotChatMessage).order_by(BotChatMessage.created_at))).all()
    assert [(row.direction, row.body) for row in rows] == [("in", "hi"), ("out", BACKEND_DOWN)]


async def test_after_24h_the_conversation_starts_fresh(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    backend = FakeRetail(store_id)
    backend.add_product("Tata Salt", 2800)
    clock = Clock()
    service = make(backend, clock)
    await service.handle(store_id, PHONE, Incoming("text", "hi"))
    await service.handle(store_id, PHONE, Incoming("reply", id="order"))
    out = await service.handle(store_id, PHONE, Incoming("text", "1 tata salt"))
    assert "Aapka cart" in out[-1].body
    clock.now += timedelta(hours=25)
    out = await service.handle(store_id, PHONE, Incoming("text", "hi"))
    assert isinstance(out[0], Buttons) and "Aapka cart" not in out[0].body
    conv = (await db.scalars(select(BotConversation))).one()
    assert conv.thread_seq == 2


async def test_unknown_store_raises(store_id: uuid.UUID) -> None:
    service = make(FakeRetail(store_id), Clock())
    with pytest.raises(UnknownStore):
        await service.handle(uuid.uuid4(), PHONE, Incoming("text", "hi"))


async def test_each_parse_is_stored_with_its_message(db: AsyncSession, store_id: uuid.UUID) -> None:
    backend = FakeRetail(store_id)
    backend.add_product("Tata Salt", 2800)
    service = make(backend, Clock())
    await service.handle(store_id, PHONE, Incoming("text", "hi"))
    await service.handle(store_id, PHONE, Incoming("reply", id="order"))
    await service.handle(store_id, PHONE, Incoming("text", "1 tata salt"))
    rows = (
        await db.scalars(
            select(BotChatMessage)
            .where(BotChatMessage.direction == "in")
            .order_by(BotChatMessage.created_at)
        )
    ).all()
    tap, typed = rows[1], rows[2]
    assert tap.parse is None  # a tap is never parsed
    assert typed.parse is not None
    [parse] = typed.parse
    assert parse["source"] == "custom" and parse["text"] == "1 tata salt"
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
            "checked": False,
        }
    ]
    assert isinstance(parse["ms"], int)


async def test_registry_rejects_unknown_store() -> None:
    missing = uuid.uuid4()
    with pytest.raises(UnknownStore, match=str(missing)):
        registry = StoreRegistry({})
        registry.enable_lookup(async_session_factory, FakePushSender())
        await registry.ensure(missing)


async def test_registry_loads_store_names() -> None:
    async with api() as client:
        raw, _ = await store(client)
    store_id = uuid.UUID(raw)
    registry = StoreRegistry({})
    registry.enable_lookup(async_session_factory, FakePushSender())
    for sid in [store_id, store_id]:
        await registry.ensure(sid)
    assert registry.store_ids() == [store_id]
    assert registry.store_name(store_id) == await registry.port(store_id).store_name()


async def test_registry_keys_each_name_to_its_own_store() -> None:
    async with api() as client:
        first_raw, _ = await store(client)
        second_raw, _ = await store(client)
    first, second = uuid.UUID(first_raw), uuid.UUID(second_raw)
    async with async_session_factory() as db:
        await db.execute(update(Store).where(Store.id == first).values(name="Asha Kirana"))
        await db.execute(update(Store).where(Store.id == second).values(name="Ravi General"))
        await db.commit()
    registry = StoreRegistry({})
    registry.enable_lookup(async_session_factory, FakePushSender())
    for sid in [second, first]:
        await registry.ensure(sid)
    assert registry.store_name(first) == "Asha Kirana"
    assert registry.store_name(second) == "Ravi General"
    assert registry.port(first).store_id == first
    assert registry.port(second).store_id == second


async def test_refused_retail_read_logs_its_code_not_the_customer(
    store_id: uuid.UUID, caplog: pytest.LogCaptureFixture
) -> None:
    backend = FakeRetail(store_id)

    async def refuse(phone: str) -> BotCustomer:
        raise RetailRefused(code="store_not_found", details={"store_id": str(store_id)})

    backend.customer = refuse  # type: ignore[method-assign]
    out = await make(backend, Clock()).handle(store_id, PHONE, Incoming("text", "hi"))
    assert out == [Text(BACKEND_DOWN)]
    logged = " ".join(record.getMessage() for record in caplog.records)
    assert "store_not_found" in logged
    assert PHONE not in logged


async def test_registry_aclose_drains_every_port() -> None:
    drained: list[uuid.UUID] = []

    class Port(FakeRetail):
        async def drain(self) -> None:
            drained.append(self.store_id)

    first, second = Port(uuid.uuid4()), Port(uuid.uuid4())
    registry = StoreRegistry({first.store_id: ("A", first), second.store_id: ("B", second)})
    await registry.aclose()
    assert sorted(drained) == sorted([first.store_id, second.store_id])


@pytest.mark.parametrize(("max_turns", "starved"), [(1, False), (3, True)])
async def test_concurrent_turns_wait_instead_of_starving_the_pool(
    store_id: uuid.UUID, max_turns: int, starved: bool
) -> None:
    """A turn holds one connection and takes a second for each retail call.

    On a two-connection pool, unbounded turns each hold one and time out waiting for
    the other (the customer gets BACKEND_DOWN); capped turns queue and all succeed.
    """
    engine = create_async_engine(
        get_settings().DATABASE_URL, pool_size=1, max_overflow=1, pool_timeout=1
    )
    sessions = async_sessionmaker(engine, expire_on_commit=False)
    try:
        port = LocalRetailAdapter(store_id, sessions, FakePushSender())
        service = BotService(
            StoreRegistry({store_id: ("Shop", port)}),
            AgentRunner(InMemorySaver()),
            sessions,
            plain_understand,
            clock=Clock(),
            max_turns=max_turns,
        )
        phones = [f"+91980000010{n}" for n in range(3)]
        replies = await asyncio.gather(
            *(service.handle(store_id, phone, Incoming("text", "hi")) for phone in phones),
            return_exceptions=True,
        )
    finally:
        await engine.dispose()
    # Starved: a turn timed out on its retail call (BACKEND_DOWN) or on its own
    # connection (the pool timeout escapes, and the webhook drops the message).
    failed = [r for r in replies if isinstance(r, BaseException) or r == [Text(BACKEND_DOWN)]]
    assert bool(failed) is starved
    if not starved:
        assert all(isinstance(reply, list) and isinstance(reply[0], Buttons) for reply in replies)


async def test_playground_preserves_live_seed_and_thread(
    db: AsyncSession, store_id: uuid.UUID, wrapping_key: None
) -> None:
    from tests.bot.conftest import connect

    cid = await connect(db, store_id, "live")
    clock = Clock()
    service = make(FakeRetail(store_id), clock)
    chat = BotConversation(
        store_id=store_id,
        customer_phone=PHONE,
        whatsapp_connection_id=cid,
        last_message_at=clock.now,
        thread_seq=3,
        seed_cart=[{"label": "live"}],
    )
    db.add(chat)
    await db.commit()
    clock.now += timedelta(days=2)
    await service.handle(store_id, PHONE, Incoming("text", "hi"))
    await db.refresh(chat)
    assert chat.thread_seq == 3 and chat.seed_cart == [{"label": "live"}]
    assert chat.whatsapp_connection_id == cid
