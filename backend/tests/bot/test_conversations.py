import uuid
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.agent.messages import Text
from src.bot.agent.types import Incoming
from src.bot.conversations import (
    IDLE_RESET,
    already_seen,
    record_in,
    record_out,
    start_new_thread,
    take_pending,
    thread_id,
    touch,
)
from src.bot.models import BotChatMessage, BotConversation
from src.shared.database import async_session_factory
from src.shared.errors import ValidationException
from src.shared.security import normalize_phone_number
from src.stores.models import Store
from tests.orders_flow import api, store


@pytest.fixture
async def db() -> AsyncIterator[AsyncSession]:
    async with async_session_factory() as session:
        yield session


async def new_store() -> uuid.UUID:
    async with api() as client:
        id_, _ = await store(client)
    return uuid.UUID(id_)


@pytest.fixture
async def store_id() -> uuid.UUID:
    return await new_store()


S = uuid.UUID("11111111-1111-1111-1111-111111111111")
PHONE = "+919800000001"


async def test_touch_keeps_the_thread_within_24h_and_starts_a_new_one_after(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    c = await touch(db, store_id=store_id, phone=PHONE, now=t0)
    assert thread_id(c).endswith(":1")
    c = await touch(db, store_id=store_id, phone=PHONE, now=t0 + timedelta(hours=23))
    assert thread_id(c).endswith(":1")
    c = await touch(db, store_id=store_id, phone=PHONE, now=t0 + timedelta(hours=47, minutes=1))
    assert thread_id(c).endswith(":2")


def test_thread_id_format() -> None:
    conv = BotConversation(store_id=S, customer_phone=PHONE, thread_seq=3)
    assert thread_id(conv) == f"{S}:{PHONE}:3"


def test_idle_reset_is_24_hours() -> None:
    assert IDLE_RESET == timedelta(hours=24)


async def test_touch_normalises_phone_and_locks_one_row(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    c = await touch(db, store_id=store_id, phone="9800000002", now=t0)
    assert c.customer_phone == "+919800000002"
    other = await touch(db, store_id=store_id, phone="+919800000002", now=t0 + timedelta(minutes=1))
    assert other.id == c.id
    assert other.thread_seq == 1


async def test_outbox_event_is_recorded_once(db: AsyncSession, store_id: uuid.UUID) -> None:
    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    conv = await touch(db, store_id=store_id, phone=PHONE, now=t0)
    first = await record_out(
        db, conv, [Text("Order #1 confirm ho gaya.")], status="pending", outbox_event_id=7
    )
    assert first is True
    second = await record_out(
        db, conv, [Text("Order #1 confirm ho gaya.")], status="pending", outbox_event_id=7
    )
    assert second is False
    rows = (
        await db.execute(select(BotChatMessage).where(BotChatMessage.outbox_event_id == 7))
    ).all()
    assert len(rows) == 1
    await db.commit()


async def test_take_pending_returns_in_order_and_marks_sent(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    conv = await touch(db, store_id=store_id, phone=PHONE, now=t0)
    await record_out(db, conv, [Text("One"), Text("Two")], status="pending")
    await db.commit()

    taken = await take_pending(db, store_id=store_id, phone=PHONE)
    assert taken == [Text("One"), Text("Two")]
    assert await take_pending(db, store_id=store_id, phone=PHONE) == []


async def test_record_in_stores_the_incoming_message(db: AsyncSession, store_id: uuid.UUID) -> None:
    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    conv = await touch(db, store_id=store_id, phone=PHONE, now=t0)
    await record_in(db, conv, Incoming("text", "hi", message_id="w1"))
    await db.commit()
    rows = (await db.scalars(select(BotChatMessage))).all()
    assert [r.direction for r in rows] == ["in"]
    assert rows[0].whatsapp_message_id == "w1"


async def test_record_in_keeps_which_button_was_tapped(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    conv = await touch(
        db, store_id=store_id, phone=PHONE, now=datetime(2026, 11, 4, 10, tzinfo=UTC)
    )
    await record_in(db, conv, Incoming("reply", id="place_order", message_id="w2"))
    await db.commit()
    row = (await db.scalars(select(BotChatMessage))).one()
    assert row.payload == {"kind": "reply", "id": "place_order"}
    assert row.whatsapp_message_id == "w2"  # the button id is never the message id


@pytest.mark.parametrize(
    "raw,expected",
    [
        ("9876543210", "+919876543210"),
        ("+91 98765-43210", "+919876543210"),
        ("+14155552671", "+14155552671"),
    ],
)
def test_normalise_matches_the_backend_rule(raw: str, expected: str) -> None:
    assert normalize_phone_number(raw) == expected


def test_normalise_rejects_bad_numbers() -> None:
    with pytest.raises(ValidationException):
        normalize_phone_number("")
    with pytest.raises(ValidationException):
        normalize_phone_number("hello")
    with pytest.raises(ValidationException):
        normalize_phone_number("12345")


T0 = datetime(2026, 11, 4, 10, tzinfo=UTC)


async def test_already_seen_is_per_store_and_ignores_missing_ids(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    other_store = await new_store()
    conv = await touch(db, store_id=store_id, phone=PHONE, now=T0)
    assert await already_seen(db, store_id, "wamid.1") is False
    await record_in(db, conv, Incoming("text", "hi", message_id="wamid.1"))
    assert await already_seen(db, store_id, "wamid.1") is True
    assert await already_seen(db, other_store, "wamid.1") is False
    assert await already_seen(db, store_id, None) is False
    assert await already_seen(db, store_id, "") is False


async def test_start_new_thread_moves_to_the_next_thread_id(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    conv = await touch(db, store_id=store_id, phone=PHONE, now=T0)
    before = thread_id(conv)
    await start_new_thread(db, conv)
    assert conv.thread_seq == 2
    assert thread_id(conv) == before[: -len(":1")] + ":2"
    await db.commit()
    again = await touch(db, store_id=store_id, phone=PHONE, now=T0 + timedelta(minutes=1))
    assert again.thread_seq == 2  # the new thread is stored, not just set on the object


async def test_record_out_without_outbox_id_stores_every_message(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    conv = await touch(db, store_id=store_id, phone=PHONE, now=T0)
    assert await record_out(db, conv, [Text("One"), Text("Two")], status="sent") is True
    rows = (await db.scalars(select(BotChatMessage).order_by(BotChatMessage.created_at))).all()
    assert [(r.body, r.send_status, r.outbox_event_id) for r in rows] == [
        ("One", "sent", None),
        ("Two", "sent", None),
    ]
    assert await record_out(db, conv, [], status="sent") is True  # nothing to store


async def test_message_store_must_match_its_conversation(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    other_store = await new_store()
    conv = await touch(db, store_id=store_id, phone=PHONE, now=T0)
    await db.commit()
    db.add(
        BotChatMessage(
            store_id=other_store,
            conversation_id=conv.id,
            direction="in",
            kind="text",
            body="hi",
        )
    )
    with pytest.raises(IntegrityError, match="fk_bot_chat_messages_conversation_store"):
        await db.flush()
    await db.rollback()


async def test_deleting_a_store_removes_its_conversations_and_messages(
    db: AsyncSession, store_id: uuid.UUID
) -> None:
    kept_store = await new_store()
    gone = await touch(db, store_id=store_id, phone=PHONE, now=T0)
    kept = await touch(db, store_id=kept_store, phone=PHONE, now=T0)
    await record_in(db, gone, Incoming("text", "hi", message_id="w-gone"))
    await record_in(db, kept, Incoming("text", "hi", message_id="w-kept"))
    await db.commit()

    await db.execute(delete(Store).where(Store.id == store_id))
    await db.commit()

    assert await db.scalar(select(func.count()).select_from(BotConversation)) == 1
    bodies = (await db.scalars(select(BotChatMessage.whatsapp_message_id))).all()
    assert bodies == ["w-kept"]
