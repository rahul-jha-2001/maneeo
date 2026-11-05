"""Conversation and chat message storage."""

import uuid
from datetime import UTC, datetime, timedelta
from typing import Literal

from sqlalchemy import select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from maneeo_bot.agent.messages import Outgoing, Text, decode, encode
from maneeo_bot.agent.types import Incoming
from maneeo_bot.models import ChatMessage, Conversation
from maneeo_bot.phones import normalize

IDLE_RESET = timedelta(hours=24)


def thread_id(conv: Conversation) -> str:
    return f"{conv.store_id}:{conv.customer_phone}:{conv.thread_seq}"


async def touch(
    db: AsyncSession, *, store_id: uuid.UUID, phone: str, now: datetime
) -> Conversation:
    """Insert the conversation, or lock the existing row FOR UPDATE.

    A conversation idle for more than IDLE_RESET starts a fresh thread. Always
    stamps last_message_at = now.
    """
    normalized = normalize(phone)
    row = await db.scalar(
        select(Conversation)
        .where(Conversation.store_id == store_id, Conversation.customer_phone == normalized)
        .with_for_update()
    )
    if row is None:
        row = Conversation(store_id=store_id, customer_phone=normalized, last_message_at=now)
        db.add(row)
        await db.flush()
        return row
    if now - row.last_message_at > IDLE_RESET:
        row.thread_seq += 1
        row.seed_cart = None  # a returned order's cart does not outlive the silence
    row.last_message_at = now
    await db.flush()
    return row


async def start_new_thread(db: AsyncSession, conv: Conversation) -> None:
    conv.thread_seq += 1
    await db.flush()


async def already_seen(db: AsyncSession, store_id: uuid.UUID, message_id: str | None) -> bool:
    """A WhatsApp redelivery: this message id is already stored for the store."""
    if not message_id:
        return False
    found = await db.scalar(
        select(ChatMessage.id).where(
            ChatMessage.store_id == store_id, ChatMessage.whatsapp_message_id == message_id
        )
    )
    return found is not None


async def record_in(db: AsyncSession, conv: Conversation, msg: Incoming) -> None:
    db.add(
        ChatMessage(
            store_id=conv.store_id,
            conversation_id=conv.id,
            direction="in",
            kind=msg.kind,
            body=msg.text,
            # a tap keeps which button it was (the body of a tap is empty)
            payload={"kind": msg.kind, "id": msg.id} if msg.kind == "reply" else {"kind": msg.kind},
            whatsapp_message_id=msg.message_id or None,
            send_status=None,
        )
    )
    await db.flush()


async def record_out(
    db: AsyncSession,
    conv: Conversation,
    msgs: list[Outgoing],
    *,
    status: Literal["pending", "sent"],
    outbox_event_id: int | None = None,
) -> bool:
    """Store replies. Returns False when the outbox id already exists."""
    values = []
    base = datetime.now(UTC)
    for index, msg in enumerate(msgs):
        values.append(
            {
                # Explicit, increasing stamps: rows of one batch would otherwise share
                # now() and tie, and the uuid id cannot break the tie in send order.
                "created_at": base + timedelta(microseconds=index),
                "store_id": conv.store_id,
                "conversation_id": conv.id,
                "direction": "out",
                "kind": type(msg).__name__,
                "body": getattr(msg, "body", ""),
                "payload": encode(msg),
                "outbox_event_id": outbox_event_id,
                "send_status": status,
            }
        )
    if not values:
        return True
    stmt = pg_insert(ChatMessage).values(values)
    if outbox_event_id is not None:
        stmt = stmt.on_conflict_do_nothing(
            index_elements=["store_id", "outbox_event_id"],
            index_where=ChatMessage.outbox_event_id.is_not(None),
        )
    else:
        stmt = stmt.on_conflict_do_nothing()
    result = await db.execute(stmt.returning(ChatMessage.id))
    inserted = len(result.all())
    return inserted > 0


async def take_pending(db: AsyncSession, *, store_id: uuid.UUID, phone: str) -> list[Outgoing]:
    """Pending outgoing messages for the conversation, in order; marks them sent."""
    conv = await db.scalar(
        select(Conversation).where(
            Conversation.store_id == store_id,
            Conversation.customer_phone == normalize(phone),
        )
    )
    if conv is None:
        return []
    rows = (
        await db.scalars(
            select(ChatMessage)
            .where(
                ChatMessage.conversation_id == conv.id,
                ChatMessage.direction == "out",
                ChatMessage.send_status == "pending",
            )
            .order_by(ChatMessage.created_at.asc(), ChatMessage.id.asc())
        )
    ).all()
    if rows:
        await db.execute(
            update(ChatMessage)
            .where(ChatMessage.id.in_([row.id for row in rows]))
            .values(send_status="sent")
        )
    return [decode(row.payload) if row.payload else Text(row.body) for row in rows]
