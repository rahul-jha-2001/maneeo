import uuid
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.agent.messages import Text
from src.bot.agent.types import Incoming
from src.bot.conversations import (
    IDLE_RESET,
    take_pending,
    thread_id,
    touch,
)
from src.bot.models import BotChatMessage, BotConversation
from src.shared.database import async_session_factory
from src.shared.errors import ValidationException
from src.shared.security import normalize_phone_number
from tests.orders_flow import api, store


@pytest.fixture
async def db() -> AsyncIterator[AsyncSession]:
    async with async_session_factory() as session:
        yield session


@pytest.fixture
async def store_id() -> uuid.UUID:
    async with api() as client:
        id_, _ = await store(client)
    return uuid.UUID(id_)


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
    from src.bot.conversations import record_out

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
    from src.bot.conversations import record_out

    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    conv = await touch(db, store_id=store_id, phone=PHONE, now=t0)
    await record_out(db, conv, [Text("One"), Text("Two")], status="pending")
    await db.commit()

    taken = await take_pending(db, store_id=store_id, phone=PHONE)
    assert taken == [Text("One"), Text("Two")]
    assert await take_pending(db, store_id=store_id, phone=PHONE) == []


async def test_record_in_stores_the_incoming_message(db: AsyncSession, store_id: uuid.UUID) -> None:
    from src.bot.conversations import record_in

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
    from src.bot.conversations import record_in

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
