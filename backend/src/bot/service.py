"""One inbound customer message, end to end."""

import asyncio
import dataclasses
import logging
import time
import uuid
from collections.abc import Awaitable, Callable
from datetime import datetime, timedelta
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.bot.agent.catalog_view import ProductView
from src.bot.agent.graph import AgentContext, item_dict
from src.bot.agent.llm_understand import AiUnavailable, LlmUnderstander
from src.bot.agent.messages import Outgoing, Text
from src.bot.agent.parser import ParsedItem
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming
from src.bot.catalogue import to_product_views
from src.bot.conversations import already_seen, record_in, record_out, thread_id, touch
from src.bot.errors import UnknownStore
from src.bot.models import BotChatMessage, BotConversation
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.provisioning import token
from src.bot.retail.local import LocalRetailAdapter
from src.bot.retail.port import RetailPort, RetailRefused, RetailUnavailable
from src.bot.whatsapp.voice import VoiceNoteFailed, VoiceNotes
from src.devices.push import PushSender
from src.shared.models import utc_now
from src.stores.models import Store

logger = logging.getLogger(__name__)

BACKEND_DOWN = "Abhi system mein dikkat hai, thodi der baad try karein"
# Shown before the bot's answer, so the customer can see what was understood.
VOICE_HEARD = '🎤 Aapne kaha: "{text}"'
# WhatsApp cuts a text or interactive body at 1024 characters (see client.py).
MAX_BODY = 1024
VOICE_FAILED = (
    "Voice note samajh nahi aaya. Apna order likh kar bhejein, "
    "ya 30 second se chhota voice note bhejein."
)
UNSUPPORTED = "Yeh message abhi samajh nahi aata. Apna order likh kar ya voice note mein bhejein."
Understand = Callable[[str, list[dict[str, Any]]], Awaitable[list[ParsedItem]]]


class StoreRegistry:
    """The stores this bot serves: one retail port per store."""

    def __init__(self, stores: dict[uuid.UUID, tuple[str, RetailPort]]) -> None:
        self._stores = stores

        self._factory: async_sessionmaker[AsyncSession] | None = None
        self._push: PushSender | None = None

    def enable_lookup(self, factory: async_sessionmaker[AsyncSession], push: PushSender) -> None:
        self._factory = factory
        self._push = push

    async def ensure(self, store_id: uuid.UUID) -> RetailPort:
        if store_id not in self._stores and self._factory and self._push:
            async with self._factory() as db:
                name = await db.scalar(select(Store.name).where(Store.id == store_id))
            if name is not None and store_id not in self._stores:
                self._stores[store_id] = (
                    name,
                    LocalRetailAdapter(store_id, self._factory, self._push),
                )
        return self.port(store_id)

    def port(self, store_id: uuid.UUID) -> RetailPort:
        try:
            return self._stores[store_id][1]
        except KeyError:
            raise UnknownStore(str(store_id)) from None

    def store_name(self, store_id: uuid.UUID) -> str:
        try:
            return self._stores[store_id][0]
        except KeyError:
            raise UnknownStore(str(store_id)) from None

    def store_ids(self) -> list[uuid.UUID]:
        return list(self._stores)

    async def aclose(self) -> None:
        """Wait for each port's background work (new-order pushes) before shutdown."""
        for _, port in self._stores.values():
            await port.drain()


def with_heard(text: str, replies: list[Outgoing]) -> list[Outgoing]:
    """Put what a voice note said at the top of the first reply.

    One message instead of two: each costs the customer about a second of sending.
    It stays separate when there is no reply or the two would not fit in one body.
    """
    heard = VOICE_HEARD.format(text=text)
    if replies:
        body = f"{heard}\n\n{replies[0].body}"
        if len(body) <= MAX_BODY:
            return [dataclasses.replace(replies[0], body=body), *replies[1:]]
    return [Text(heard), *replies]


class BotService:
    def __init__(
        self,
        registry: StoreRegistry,
        runner: AgentRunner,
        sessionmaker: async_sessionmaker[AsyncSession],
        understand: Understand | None = None,
        clock: Callable[[], datetime] = utc_now,
        max_turns: int = 4,
        voice: VoiceNotes | None = None,
    ) -> None:
        self._registry = registry
        self._voice = voice
        # A turn holds one pooled connection for its whole length (the conversation lock,
        # across the LLM call) and takes a second from the same pool for each retail
        # call. Unbounded turns (a webhook burst) could each hold one and wait forever
        # for another, stalling retail requests too; this cap keeps 2 x turns under the
        # pool size.
        self._turns = asyncio.Semaphore(max_turns)
        self._runner = runner
        self._sessionmaker = sessionmaker
        self._understand = understand
        self._clock = clock
        self._background: set[asyncio.Task[None]] = set()  # held so they are not collected
        # Called once queued replies are committed, so the sender sends them now
        # instead of at its next poll. Set by start_bot.
        self.wake_sender: Callable[[], None] | None = None

    def _recording_understand(
        self, catalogue: list[ProductView], parses: list[dict[str, Any]]
    ) -> Understand:
        """The parser for one message: the LLM sees the store's catalogue, and every call
        is recorded (what the model said, what was kept, how long it took)."""
        base = self._understand

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            trace: dict[str, Any] = {"text": text}
            started = time.perf_counter()
            parses.append(trace)
            try:
                if isinstance(base, LlmUnderstander):
                    items = await base(text, cart, catalogue=catalogue, trace=trace)
                elif base is not None:
                    trace["source"] = "custom"
                    items = await base(text, cart)
                else:  # no model configured: no orders, never a spelling guess
                    trace["source"] = "unavailable"
                    logger.error("agent.llm_not_configured")
                    raise AiUnavailable("not_configured")
            except Exception as exc:
                trace["error"] = type(exc).__name__
                raise
            finally:
                trace["ms"] = round((time.perf_counter() - started) * 1000)
            trace["items"] = [item_dict(item) for item in items]
            return items

        return understand

    async def owner_echo(
        self,
        store_id: uuid.UUID,
        cid: uuid.UUID,
        phone: str,
        wamid: str,
        body: str,
        kind: str,
        minutes: int,
    ) -> None:
        async with self._sessionmaker() as db, db.begin():
            route = await db.get(Connection, cid, with_for_update={"read": True})
            if not route or route.status != "active" or route.store_id != store_id:
                return
            now = self._clock()
            conv = await touch(db, store_id=store_id, phone=phone, now=now, connection_id=cid)
            refresh_only = kind in ("edit", "revoke", "edited", "revoked")
            if not refresh_only and await already_seen(db, store_id, wamid):
                return
            conv.bot_paused_until = now + timedelta(minutes=minutes)
            if not refresh_only:
                db.add(
                    BotChatMessage(
                        store_id=store_id,
                        conversation_id=conv.id,
                        whatsapp_connection_id=cid,
                        author="owner",
                        direction="out",
                        kind=kind[:20],
                        body=body,
                        whatsapp_message_id=wamid,
                        send_status="sent",
                    )
                )

    async def handle(
        self,
        store_id: uuid.UUID,
        phone: str,
        msg: Incoming,
        *,
        queue: bool = False,
        connection_id: uuid.UUID | None = None,
    ) -> list[Outgoing]:
        port = await self._registry.ensure(store_id)  # raises UnknownStore before any write
        notice: str | None = None
        if msg.kind == "unsupported":
            notice = UNSUPPORTED
        elif msg.kind == "audio":
            heard = await self._hear(store_id, phone, msg, connection_id)
            if heard is None:
                return []
            if isinstance(heard, Incoming):
                msg = heard
            else:
                notice = heard
        async with self._turns:
            replies = await self._turn(port, store_id, phone, msg, queue, connection_id, notice)
        if queue and replies and self.wake_sender is not None:
            self.wake_sender()  # the turn's transaction has committed: the rows are visible
        return replies

    async def _hear(
        self,
        store_id: uuid.UUID,
        phone: str,
        msg: Incoming,
        connection_id: uuid.UUID | None,
    ) -> Incoming | str | None:
        """Transcribe a voice note before the turn takes the conversation lock.

        Returns the note as voice-marked text, a notice to send instead when it cannot be
        understood, or ``None`` when no answer is due (a redelivery, a stopped route, or a
        chat the owner has paused). Those cases are checked first so a note is not sent
        for transcription, and paid for, twice.
        """
        if self._voice is None or connection_id is None:
            return VOICE_FAILED
        async with self._sessionmaker() as db:
            route = await db.get(Connection, connection_id)
            if not route or route.status != "active" or route.store_id != store_id:
                return None
            if await already_seen(db, store_id, msg.message_id):
                return None
            paused = await db.scalar(
                select(BotConversation.bot_paused_until).where(
                    BotConversation.store_id == store_id,
                    BotConversation.customer_phone == phone,
                )
            )
            if paused and paused > self._clock():
                return None
            try:
                secret = await token(db, route.credential_ref, route.store_id)
            except ValueError:
                logger.warning("voice note skipped for store %s: credential_error", store_id)
                return VOICE_FAILED
        if msg.message_id:
            # Speech-to-text takes seconds: show "typing..." now, alongside it.
            task = asyncio.create_task(
                self._voice.typing(route.meta_phone_number_id, msg.message_id, secret)
            )
            self._background.add(task)
            task.add_done_callback(self._background.discard)
        try:
            text = await self._voice.text(msg.media_id, secret)
        except VoiceNoteFailed as exc:
            logger.warning("voice note failed for store %s: %s", store_id, exc.reason)
            return VOICE_FAILED
        return dataclasses.replace(msg, kind="text", text=text, voice=True)

    async def _turn(
        self,
        port: RetailPort,
        store_id: uuid.UUID,
        phone: str,
        msg: Incoming,
        queue: bool,
        connection_id: uuid.UUID | None,
        notice: str | None = None,
    ) -> list[Outgoing]:
        async with self._sessionmaker() as db, db.begin():
            if connection_id:
                route = await db.get(Connection, connection_id, with_for_update={"read": True})
                if not route or route.status != "active" or route.store_id != store_id:
                    return []
            conv = await touch(
                db, store_id=store_id, phone=phone, now=self._clock(), connection_id=connection_id
            )
            # The conversation row is locked, so concurrent redeliveries queue here.
            if await already_seen(db, store_id, msg.message_id):
                return []
            incoming = await record_in(db, conv, msg, connection_id)
            if connection_id and conv.bot_paused_until and conv.bot_paused_until > self._clock():
                return []
            if notice is not None:
                replies: list[Outgoing] = [Text(notice)]
                await record_out(
                    db,
                    conv,
                    replies,
                    connection_id=connection_id,
                    status="pending" if queue else "sent",
                )
                return replies
            try:
                catalogue = await port.catalogue()
                customer = await port.customer(conv.customer_phone)
            except (RetailUnavailable, RetailRefused) as exc:
                # The adapter already logged an unavailable cause; a refusal is logged by
                # its code (never the customer's phone or message).
                logger.warning(
                    "retail read failed for store %s: %s %s",
                    store_id,
                    type(exc).__name__,
                    getattr(exc, "code", ""),
                )
                replies = [Text(BACKEND_DOWN)]
                await record_out(
                    db,
                    conv,
                    replies,
                    connection_id=connection_id,
                    status="pending" if queue else "sent",
                )
                return replies
            views = to_product_views(catalogue)
            parses: list[dict[str, Any]] = []
            context = AgentContext(
                store_name=self._registry.store_name(store_id),
                customer_name=customer.name,
                catalogue=views,
                understand=self._recording_understand(views, parses),
                phone=conv.customer_phone,
                orders=port,
                last_delivery_address=customer.last_delivery_address,
                conversation_id=conv.id,
                whatsapp_connection_id=connection_id,
            )
            if connection_id is None and conv.whatsapp_connection_id:
                replies = await self._runner.handle(
                    f"{thread_id(conv)}:playground", msg, context, None
                )
            else:
                replies = await self._runner.handle(thread_id(conv), msg, context, conv.seed_cart)
                conv.seed_cart = None
            if msg.voice:
                replies = with_heard(msg.text, replies)
            if parses:
                incoming.parse = parses
            await record_out(
                db,
                conv,
                replies,
                connection_id=connection_id,
                status="pending" if queue else "sent",
            )
            return replies
