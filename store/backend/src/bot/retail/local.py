"""In-process retail access with a separate database session per call."""

import asyncio
import logging
import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Literal

from sqlalchemy.exc import DBAPIError
from sqlalchemy.exc import TimeoutError as DatabaseTimeout
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.bot.retail.catalogue import load_bot_catalogue, load_revisions
from src.bot.retail.outbox import ack_events, pending_events
from src.bot.retail.placement import place_bot_order
from src.bot.retail.port import OrderTotalChanged, RetailRefused, RetailUnavailable
from src.bot.retail.schemas import (
    BotCatalogue,
    BotCustomer,
    BotOrder,
    BotOutboxItem,
    BotPlaceOrderRequest,
)
from src.bot.retail.views import bill_totals, load_customer, to_bot_order
from src.devices.push import PushSender, notify_new_order
from src.orders.service import OrderService
from src.shared.errors import AppException, OrderTotalChangedException, StoreNotFoundException
from src.stores.models import Store

logger = logging.getLogger(__name__)

DRAIN_SECONDS = 5.0


def failure_reason(exc: BaseException) -> str:
    """A loggable reason for a database failure, without row data.

    Not exc_info and not str(exc): SQLAlchemy's message includes the statement's
    parameters, and a server error's DETAIL line can quote row values such as a
    customer's phone number. A server-side error is logged by SQLSTATE and its primary
    message only. A client-side connection failure (refused, auth, too many clients)
    has no SQLSTATE; its driver message carries no row data and is the useful part.
    """
    orig = getattr(exc, "orig", None)
    name = type(exc).__name__
    sqlstate = getattr(orig, "sqlstate", None)
    if sqlstate:
        primary = getattr(getattr(orig, "diag", None), "message_primary", None)
        return f"{name} SQLSTATE {sqlstate}: {primary or 'no message'}"
    message = str(orig if orig is not None else exc).strip()
    return f"{name}: {message}" if message else name


class LocalRetailAdapter:
    def __init__(
        self,
        store_id: uuid.UUID,
        session_factory: async_sessionmaker[AsyncSession],
        push_sender: PushSender,
    ) -> None:
        self.store_id = store_id
        self._session_factory = session_factory
        self._push_sender = push_sender
        self._catalogue: BotCatalogue | None = None
        self._tasks: set[asyncio.Task[None]] = set()

    @asynccontextmanager
    async def _session(self) -> AsyncIterator[AsyncSession]:
        try:
            # Closing the session rolls back any transaction left open by reads or errors.
            async with self._session_factory() as db:
                yield db
        except OrderTotalChangedException as exc:
            raise OrderTotalChanged(
                total_paise=exc.details["total_paise"], lines=exc.details["lines"]
            ) from exc
        except AppException as exc:
            raise RetailRefused(code=exc.code, details=exc.details) from exc
        except (DBAPIError, DatabaseTimeout, TimeoutError) as exc:
            logger.error(
                "Retail database failure for store %s: %s", self.store_id, failure_reason(exc)
            )
            raise RetailUnavailable("Retail database unavailable") from exc

    async def store_name(self) -> str:
        async with self._session() as db:
            store = await db.get(Store, self.store_id)
            if store is None:
                raise StoreNotFoundException()
            return store.name

    async def catalogue(self) -> BotCatalogue:
        async with self._session() as db:
            revisions = await load_revisions(db, self.store_id)
            cached = self._catalogue
            if cached is not None and revisions == (cached.catalog_revision, cached.stock_revision):
                return cached
            catalogue = await load_bot_catalogue(db, self.store_id)
        self._catalogue = catalogue
        return catalogue

    async def customer(self, phone: str) -> BotCustomer:
        async with self._session() as db:
            return await load_customer(db, self.store_id, phone)

    async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]:
        if state not in ("open", "past"):
            raise RetailRefused(code="invalid_status", details={"state": state})
        async with self._session() as db:
            load_orders = (
                OrderService.open_orders_for
                if state == "open"
                else OrderService.recent_completed_for
            )
            orders = await load_orders(db, store_id=self.store_id, customer_phone=phone)
            totals = await bill_totals(db, orders)
            return [
                to_bot_order(order, totals.get(order.bill_id) if order.bill_id else None)
                for order in orders
            ]

    async def place_order(
        self,
        order: BotPlaceOrderRequest,
        idempotency_key: uuid.UUID,
        *,
        whatsapp_connection_id: uuid.UUID | None = None,
    ) -> BotOrder:
        async with self._session() as db:
            placed = await place_bot_order(
                db,
                store_id=self.store_id,
                payload=order,
                idempotency_key=idempotency_key,
                whatsapp_connection_id=whatsapp_connection_id,
            )
        if placed.created_now:
            # The shared push helper opens a backend session after placement commits.
            task = asyncio.create_task(notify_new_order(placed.order_id, self._push_sender))
            self._tasks.add(task)
            task.add_done_callback(self._tasks.discard)
        return placed.order

    async def drain(self, timeout: float = DRAIN_SECONDS) -> None:
        """Wait for outstanding pushes after callers have stopped placing orders.

        Bounded, so one hung push cannot hold shutdown past Cloud Run's grace period.
        notify_new_order never raises; a push still running at the deadline is cancelled.
        """
        if not self._tasks:
            return
        _, late = await asyncio.wait(list(self._tasks), timeout=timeout)
        if late:
            logger.warning(
                "Cancelled %d new-order pushes still running at shutdown for store %s",
                len(late),
                self.store_id,
            )
            for task in late:
                task.cancel()
            await asyncio.gather(*late, return_exceptions=True)

    async def outbox(self, limit: int = 50) -> list[BotOutboxItem]:
        if not 1 <= limit <= 100:
            raise ValueError(f"outbox limit must be between 1 and 100, got {limit}")
        async with self._session() as db:
            events = await pending_events(db, self.store_id, limit)
            return [BotOutboxItem.model_validate(item) for item in events]

    async def ack(self, ids: list[int]) -> int:
        # The HTTP API capped a batch at 100 (BotOutboxAck); outbox() never returns more.
        if len(ids) > 100:
            raise ValueError(f"ack takes at most 100 ids, got {len(ids)}")
        async with self._session() as db:
            count = await ack_events(db, self.store_id, ids)
            await db.commit()
            return count
