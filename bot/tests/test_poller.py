import uuid

from langgraph.checkpoint.memory import InMemorySaver
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from maneeo_bot.agent.messages import Buttons, Text
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming
from maneeo_bot.conversations import take_pending
from maneeo_bot.models import ChatMessage
from maneeo_bot.poller import Poller
from maneeo_bot.service import BotService, StoreRegistry
from tests.fake_backend import FakeBackend
from tests.test_status_messages import make_event

STORE = uuid.uuid4()
PHONE = "+919800000001"


async def setup(db: AsyncSession, backend: FakeBackend) -> tuple[Poller, BotService]:
    registry = await StoreRegistry.from_keys(["k1"], "http://backend", backend.transport())
    sessionmaker = async_sessionmaker(db.bind, expire_on_commit=False)
    runner = AgentRunner(InMemorySaver())
    return Poller(registry, sessionmaker, runner, 5), BotService(registry, runner, sessionmaker)


def event_dict(event_id: int, status: str, **kw) -> dict:  # type: ignore[no-untyped-def,type-arg]
    event = make_event(status, **kw)
    event.id = event_id
    return event.model_dump(mode="json")


async def test_events_become_pending_messages_and_are_acked(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    backend.events = [event_dict(11, "accepted", number=1)]
    poller, _ = await setup(db, backend)
    assert await poller.run_once() == 1
    taken = await take_pending(db, store_id=STORE, phone=PHONE)
    assert taken == [Text("Order #1 confirm ho gaya.")]
    assert backend.acked == [11]


async def test_same_event_twice_gives_one_message(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    event = event_dict(12, "accepted", number=1)
    backend.events = [event]
    poller, _ = await setup(db, backend)
    await poller.run_once()
    backend.events = [event]  # the ack was lost: the backend sends it again
    await poller.run_once()
    rows = (await db.scalars(select(ChatMessage).where(ChatMessage.outbox_event_id == 12))).all()
    assert len(rows) == 1


async def test_poller_survives_a_backend_error(db: AsyncSession) -> None:
    store_b = uuid.uuid4()
    a, b = FakeBackend(STORE), FakeBackend(store_b)
    a.outbox_status = 503
    b.events = [event_dict(21, "accepted", number=2)]
    import httpx

    def route(request: httpx.Request) -> httpx.Response:
        # one transport for both stores, picked by the key header
        backend = a if request.headers["X-Bot-Key"] == "ka" else b
        return backend.handler()(request)

    registry = await StoreRegistry.from_keys(
        ["ka", "kb"], "http://backend", httpx.MockTransport(route)
    )
    poller = Poller(
        registry,
        async_sessionmaker(db.bind, expire_on_commit=False),
        AgentRunner(InMemorySaver()),
        5,
    )
    assert await poller.run_once() == 1
    assert b.acked == [21]


async def test_returned_order_reloads_the_cart(db: AsyncSession) -> None:
    backend = FakeBackend(STORE)
    salt = backend.add_product("Tata Salt", 2800)
    option = salt["options"][0]
    line = {
        "product_id": salt["id"],
        "selling_option_id": option["id"],
        "product_name": "Tata Salt",
        "selling_option_label": "1 kg",
        "base_quantity": 2000,
        "packed_base_quantity": 2000,
        "line_total_paise": 5600,
    }
    backend.events = [event_dict(31, "returned", number=5, lines=[line])]
    poller, service = await setup(db, backend)
    await poller.run_once()
    (msg,) = await take_pending(db, store_id=STORE, phone=PHONE)
    assert isinstance(msg, Buttons)
    assert "Order #5 wapas aa gaya" in msg.body and "Tata Salt" in msg.body
    assert [b.id for b in msg.buttons] == ["place_order", "add_more"]

    out = await service.handle(STORE, PHONE, Incoming("reply", id="place_order"))
    assert [b.id for b in out[-1].buttons] == ["pickup", "delivery"]  # type: ignore[union-attr]
    out = await service.handle(STORE, PHONE, Incoming("reply", id="pickup"))
    assert "Tata Salt: 2 × 1 kg = ₹56" in out[-1].body  # type: ignore[union-attr]
