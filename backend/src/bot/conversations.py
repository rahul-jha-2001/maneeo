"""Conversation and chat message storage."""

import uuid
from datetime import UTC, datetime, timedelta
from typing import Literal

from sqlalchemy import select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.agent.messages import Outgoing, Text, decode, encode
from src.bot.agent.types import Incoming
from src.bot.models import BotChatMessage, BotConversation
from src.shared.security import normalize_phone_number

IDLE_RESET = timedelta(hours=24)


def thread_id(conv: BotConversation) -> str:
    return f"{conv.store_id}:{conv.customer_phone}:{conv.thread_seq}"


def bind_thread(conv: BotConversation, connection_id: uuid.UUID) -> None:
    if conv.whatsapp_connection_id != connection_id:
        conv.thread_seq += 1
        conv.seed_cart = None
        conv.bot_paused_until = None
        conv.whatsapp_connection_id = connection_id


async def touch(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    phone: str,
    now: datetime,
    connection_id: uuid.UUID | None = None,
    event: bool = False,
    event_connection_id: uuid.UUID | None = None,
) -> BotConversation:
    """Insert the conversation, or lock the existing row FOR UPDATE.

    A conversation idle for more than IDLE_RESET starts a fresh thread. Always
    stamps last_message_at = now.
    """
    normalized = normalize_phone_number(phone)
    lock_conversation = (
        select(BotConversation)
        .where(BotConversation.store_id == store_id, BotConversation.customer_phone == normalized)
        .with_for_update()
    )
    row = await db.scalar(lock_conversation)
    if row is None:
        # Two workers may see a new phone before either has a row to lock.
        insert = (
            pg_insert(BotConversation)
            .values(
                store_id=store_id,
                customer_phone=normalized,
                last_message_at=now,
                whatsapp_connection_id=connection_id,
            )
            .on_conflict_do_nothing(constraint="uq_bot_conversations_store_phone")
            .returning(BotConversation)
        )
        row = await db.scalar(insert)
        if row is not None:
            # Safe to return without SELECT ... FOR UPDATE: until this transaction
            # commits, the new row is invisible to others and a competing insert waits
            # on it, so turns for this customer stay serialised. Do not "simplify" away.
            return row
        row = (await db.execute(lock_conversation)).scalar_one()
    if not event and connection_id is None and row.whatsapp_connection_id:
        return row
    if event and row.whatsapp_connection_id != event_connection_id:
        return row
    if connection_id and connection_id != row.whatsapp_connection_id:
        bind_thread(row, connection_id)
    elif now - row.last_message_at > IDLE_RESET:
        row.thread_seq += 1
        row.seed_cart = None  # a returned order's cart does not outlive the silence
    row.last_message_at = now
    await db.flush()
    return row


async def start_new_thread(db: AsyncSession, conv: BotConversation) -> None:
    conv.thread_seq += 1
    await db.flush()


async def already_seen(db: AsyncSession, store_id: uuid.UUID, message_id: str | None) -> bool:
    """A WhatsApp redelivery: this message id is already stored for the store."""
    if not message_id:
        return False
    found = await db.scalar(
        select(BotChatMessage.id).where(
            BotChatMessage.store_id == store_id, BotChatMessage.whatsapp_message_id == message_id
        )
    )
    return found is not None


async def record_in(
    db: AsyncSession, conv: BotConversation, msg: Incoming, connection_id: uuid.UUID | None = None
) -> BotChatMessage:
    # A voice note is stored as its transcript, so the chat history reads like text.
    kind = "voice" if msg.voice else msg.kind
    payload: dict[str, str] = {"kind": kind}
    if msg.kind == "reply":
        payload["id"] = msg.id  # a tap keeps which button it was (its body is empty)
    if msg.media_id:
        payload["media_id"] = msg.media_id
    if msg.media_type:
        payload["media_type"] = msg.media_type
    row = BotChatMessage(
        store_id=conv.store_id,
        conversation_id=conv.id,
        direction="in",
        author="customer",
        whatsapp_connection_id=connection_id,
        kind=kind,
        body=msg.text,
        payload=payload,
        whatsapp_message_id=msg.message_id or None,
        send_status=None,
    )
    db.add(row)
    await db.flush()
    return row


async def record_out(
    db: AsyncSession,
    conv: BotConversation,
    msgs: list[Outgoing],
    *,
    status: Literal["pending", "sent", "failed"],
    failure_reason: str | None = None,
    outbox_event_id: int | None = None,
    connection_id: uuid.UUID | None = None,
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
                "whatsapp_connection_id": connection_id,
                "kind": type(msg).__name__,
                "body": getattr(msg, "body", ""),
                "payload": encode(msg),
                "outbox_event_id": outbox_event_id,
                "send_status": status,
                "failure_reason": failure_reason,
            }
        )
    if not values:
        return True
    stmt = pg_insert(BotChatMessage).values(values)
    if outbox_event_id is not None:
        stmt = stmt.on_conflict_do_nothing(
            index_elements=["store_id", "outbox_event_id"],
            index_where=BotChatMessage.outbox_event_id.is_not(None),
        )
    else:
        stmt = stmt.on_conflict_do_nothing()
    result = await db.execute(stmt.returning(BotChatMessage.id))
    inserted = len(result.all())
    return inserted > 0


async def take_pending(db: AsyncSession, *, store_id: uuid.UUID, phone: str) -> list[Outgoing]:
    """Pending outgoing messages for the conversation, in order; marks them sent."""
    conv = await db.scalar(
        select(BotConversation).where(
            BotConversation.store_id == store_id,
            BotConversation.customer_phone == normalize_phone_number(phone),
        )
    )
    if conv is None:
        return []
    rows = (
        await db.scalars(
            select(BotChatMessage)
            .where(
                BotChatMessage.conversation_id == conv.id,
                BotChatMessage.direction == "out",
                BotChatMessage.send_status == "pending",
                BotChatMessage.whatsapp_connection_id.is_(None),
            )
            .order_by(BotChatMessage.created_at.asc(), BotChatMessage.id.asc())
        )
    ).all()
    if rows:
        await db.execute(
            update(BotChatMessage)
            .where(BotChatMessage.id.in_([row.id for row in rows]))
            .values(send_status="sent")
        )
    return [decode(row.payload) if row.payload else Text(row.body) for row in rows]
