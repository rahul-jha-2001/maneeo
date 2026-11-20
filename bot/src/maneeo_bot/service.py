"""One inbound customer message, end to end."""

import logging
import time
import uuid
from collections.abc import Awaitable, Callable
from datetime import UTC, datetime
from typing import Any

import httpx
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from maneeo_bot.agent.catalog_view import ProductView
from maneeo_bot.agent.graph import AgentContext, item_dict
from maneeo_bot.agent.llm_understand import LlmUnderstander
from maneeo_bot.agent.messages import Outgoing, Text
from maneeo_bot.agent.parser import ParsedItem, parse_order_text
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming
from maneeo_bot.catalogue import to_product_views
from maneeo_bot.client import BackendUnavailable, BotApiError, ManeeoClient
from maneeo_bot.conversations import already_seen, record_in, record_out, thread_id, touch

logger = logging.getLogger(__name__)

BACKEND_DOWN = "Abhi system mein dikkat hai, thodi der baad try karein"
Understand = Callable[[str, list[dict[str, Any]]], Awaitable[list[ParsedItem]]]


def utc_now() -> datetime:
    return datetime.now(UTC)


class UnknownStore(Exception):
    pass


class StoreRegistry:
    """The stores this bot serves: one backend client per bot key."""

    def __init__(self, stores: dict[uuid.UUID, tuple[str, ManeeoClient]]) -> None:
        self._stores = stores

    @classmethod
    async def from_keys(
        cls,
        keys: list[str],
        base_url: str,
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> "StoreRegistry":
        stores: dict[uuid.UUID, tuple[str, ManeeoClient]] = {}
        for key in keys:
            client = ManeeoClient(base_url, key, transport=transport)
            info = await client.store()
            stores[info.store_id] = (info.name, client)
        return cls(stores)

    def client(self, store_id: uuid.UUID) -> ManeeoClient:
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
        for _, client in self._stores.values():
            await client.aclose()


class BotService:
    def __init__(
        self,
        registry: StoreRegistry,
        runner: AgentRunner,
        sessionmaker: async_sessionmaker[AsyncSession],
        understand: Understand | None = None,
        clock: Callable[[], datetime] = utc_now,
    ) -> None:
        self._registry = registry
        self._runner = runner
        self._sessionmaker = sessionmaker
        self._understand = understand
        self._clock = clock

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
                else:
                    trace["source"] = "plain"
                    items = parse_order_text(text)
            except Exception as exc:
                trace["error"] = type(exc).__name__
                raise
            finally:
                trace["ms"] = round((time.perf_counter() - started) * 1000)
            trace["items"] = [item_dict(item) for item in items]
            return items

        return understand

    async def handle(
        self, store_id: uuid.UUID, phone: str, msg: Incoming, *, queue: bool = False
    ) -> list[Outgoing]:
        client = self._registry.client(store_id)  # raises UnknownStore before any write
        async with self._sessionmaker() as db, db.begin():
            conv = await touch(db, store_id=store_id, phone=phone, now=self._clock())
            # The conversation row is locked, so concurrent redeliveries queue here.
            if await already_seen(db, store_id, msg.message_id):
                return []
            incoming = await record_in(db, conv, msg)
            try:
                catalogue = await client.catalogue()
                customer = await client.customer(conv.customer_phone)
            except (BackendUnavailable, BotApiError) as exc:
                logger.warning("backend unavailable for store %s: %s", store_id, type(exc).__name__)
                replies: list[Outgoing] = [Text(BACKEND_DOWN)]
                await record_out(db, conv, replies, status="pending" if queue else "sent")
                return replies
            views = to_product_views(catalogue)
            parses: list[dict[str, Any]] = []
            context = AgentContext(
                store_name=self._registry.store_name(store_id),
                customer_name=customer.name,
                catalogue=views,
                understand=self._recording_understand(views, parses),
                phone=conv.customer_phone,
                orders=client,
                last_delivery_address=customer.last_delivery_address,
                conversation_id=conv.id,
            )
            replies = await self._runner.handle(thread_id(conv), msg, context, conv.seed_cart)
            conv.seed_cart = None  # used: the thread now carries the cart itself
            if parses:
                incoming.parse = parses
            await record_out(db, conv, replies, status="pending" if queue else "sent")
            return replies
