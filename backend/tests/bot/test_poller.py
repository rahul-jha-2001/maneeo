import asyncio
import uuid
from typing import Any

from langgraph.checkpoint.memory import InMemorySaver
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.agent.messages import Buttons, Text
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming
from src.bot.conversations import take_pending
from src.bot.models import BotChatMessage, BotConversation
from src.bot.poller import Poller
from src.bot.retail.schemas import BotOutboxItem
from src.bot.service import BotService, StoreRegistry
from src.shared.database import async_session_factory
from tests.bot.fake_retail import FakeRetail, plain_understand
from tests.bot.test_status_messages import make_event
from tests.orders_flow import api, store

PHONE = "+919800000001"


def setup(backend: FakeRetail) -> tuple[Poller, BotService]:
    registry = StoreRegistry({backend.store_id: (backend.name, backend)})
    sessionmaker = async_session_factory
    runner = AgentRunner(InMemorySaver())
    return Poller(registry, sessionmaker, runner, 5), BotService(
        registry, runner, sessionmaker, plain_understand
    )


def event_dict(event_id: int, status: str, **kw: Any) -> dict[str, Any]:
    event = make_event(status, **kw)
    event.id = event_id
    return event.model_dump(mode="json")


async def test_events_become_pending_messages_and_are_acked(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    backend = FakeRetail(store_id)
    backend.events = [event_dict(11, "accepted", number=1)]
    poller, _ = setup(backend)
    assert await poller.run_once() == 1
    taken = await take_pending(db, store_id=store_id, phone=PHONE)
    assert taken == [Text("Order #1 confirm ho gaya.")]
    assert backend.acked == [11]


async def test_same_event_twice_gives_one_message(db: AsyncSession, store_id: uuid.UUID) -> None:
    backend = FakeRetail(store_id)
    event = event_dict(12, "accepted", number=1)
    backend.events = [event]
    poller, _ = setup(backend)
    await poller.run_once()
    backend.events = [event]  # the ack was lost: the backend sends it again
    await poller.run_once()
    rows = (
        await db.scalars(select(BotChatMessage).where(BotChatMessage.outbox_event_id == 12))
    ).all()
    assert len(rows) == 1


async def test_poller_survives_a_backend_error(store_id: uuid.UUID) -> None:
    async with api() as client:
        raw, _ = await store(client, uid="other-owner", phone="+919800000098")
    store_b = uuid.UUID(raw)
    a, b = FakeRetail(store_id), FakeRetail(store_b)
    a.outbox_fails = True
    b.events = [event_dict(21, "accepted", number=2)]
    registry = StoreRegistry({store_id: (a.name, a), store_b: (b.name, b)})
    poller = Poller(registry, async_session_factory, AgentRunner(InMemorySaver()), 5)
    assert await poller.run_once() == 1
    assert b.acked == [21]


async def test_returned_order_reloads_the_cart(db: AsyncSession, store_id: uuid.UUID) -> None:
    backend = FakeRetail(store_id)
    backend.customer_data["name"] = "Asha"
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
    poller, service = setup(backend)
    await poller.run_once()
    (msg,) = await take_pending(db, store_id=store_id, phone=PHONE)
    assert isinstance(msg, Buttons)
    assert "Order #5 wapas aa gaya" in msg.body and "Tata Salt" in msg.body
    assert [b.id for b in msg.buttons] == ["place_order", "add_more"]

    out = await service.handle(store_id, PHONE, Incoming("reply", id="place_order"))
    assert [b.id for b in out[-1].buttons] == ["pickup", "delivery"]  # type: ignore[union-attr]
    out = await service.handle(store_id, PHONE, Incoming("reply", id="pickup"))
    assert "Tata Salt: 2 × 1 kg = ₹56" in out[-1].body


async def test_same_event_twice_materialises_once(db: AsyncSession, store_id: uuid.UUID) -> None:
    backend = FakeRetail(store_id)
    backend.events = [event_dict(41, "returned", number=5)]
    (event,) = [BotOutboxItem.model_validate(item) for item in backend.events]
    poller, _ = setup(backend)
    other_poller, _ = setup(backend)
    await asyncio.gather(
        poller._handle(store_id, backend, event),
        other_poller._handle(store_id, backend, event),
    )
    rows = (
        await db.scalars(select(BotChatMessage).where(BotChatMessage.outbox_event_id == 41))
    ).all()
    assert len(rows) == 1
    conversation = await db.get(BotConversation, rows[0].conversation_id)
    assert conversation is not None
    assert conversation.thread_seq == 2


async def test_returned_event_redelivered_after_commit_resets_the_thread_once(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    """A lost ack: the first delivery committed, then the same event comes back."""
    backend = FakeRetail(store_id)
    backend.events = [event_dict(42, "returned", number=6)]
    (event,) = [BotOutboxItem.model_validate(item) for item in backend.events]
    poller, _ = setup(backend)
    await poller._handle(store_id, backend, event)
    await poller._handle(store_id, backend, event)
    rows = (
        await db.scalars(select(BotChatMessage).where(BotChatMessage.outbox_event_id == 42))
    ).all()
    assert len(rows) == 1
    conversation = await db.get(BotConversation, rows[0].conversation_id)
    assert conversation is not None
    assert conversation.thread_seq == 2


async def test_old_route_does_not_reset_new_thread(
    db: AsyncSession, store_id: uuid.UUID, wrapping_key: None
) -> None:
    from src.bot.onboarding.models import StoreWhatsAppConnection
    from tests.bot.conftest import connect

    old = await connect(db, store_id, "old")
    route = await db.get(StoreWhatsAppConnection, old)
    assert route
    route.status = "retired"
    await db.commit()
    new = await connect(db, store_id, "new")
    conv = BotConversation(
        store_id=store_id, customer_phone=PHONE, whatsapp_connection_id=new, thread_seq=5
    )
    db.add(conv)
    await db.commit()
    backend = FakeRetail(store_id)
    backend.events = [{**event_dict(8, "returned"), "whatsapp_connection_id": str(old)}]
    poller, _ = setup(backend)
    assert await poller.run_once() == 1
    await db.refresh(conv)
    assert conv.thread_seq == 5 and conv.whatsapp_connection_id == new
    row = await db.scalar(select(BotChatMessage))
    assert row and row.send_status == "failed" and row.failure_reason == "connection_retired"
