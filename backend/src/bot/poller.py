"""Delivers the backend outbox to customers as chat messages."""

import asyncio
import logging
import uuid

from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.bot.agent.amounts import Fit
from src.bot.agent.cart import CartLine, add_line
from src.bot.agent.messages import Buttons, Outgoing, Text
from src.bot.agent.presenters import cart_view
from src.bot.agent.runner import AgentRunner
from src.bot.catalogue import to_product_views
from src.bot.conversations import record_out, start_new_thread, touch
from src.bot.retail.port import RetailPort
from src.bot.retail.schemas import BotCatalogue, BotOrder, BotOutboxItem
from src.bot.service import StoreRegistry
from src.bot.status_messages import render
from src.shared.models import utc_now

logger = logging.getLogger(__name__)


def seed_from_order(order: BotOrder, catalogue: BotCatalogue) -> list[CartLine]:
    """The returned order's lines as cart lines at today's prices; unknown products drop."""
    views = {str(p.id): p for p in to_product_views(catalogue)}
    cart: list[CartLine] = []
    for line in order.lines:
        product = views.get(str(line.product_id))
        if product is None or not product.in_stock:
            continue
        option = next((o for o in product.options if o.id == line.selling_option_id), None)
        if option is None:
            continue
        cart, _ = add_line(cart, product, Fit(option, line.base_quantity))
    return cart


def returned_message(order: BotOrder, cart: list[CartLine]) -> Outgoing:
    head = f"Order #{order.number} wapas aa gaya. Kya badalna hai?"
    if not cart:
        return Text(head)
    view = cart_view(cart, None)
    # One message: an outbox event maps to one chat row (unique per event id).
    return Buttons(f"{head}\n\n{view.body}", view.buttons)


class Poller:
    def __init__(
        self,
        registry: StoreRegistry,
        sessionmaker: async_sessionmaker[AsyncSession],
        runner: AgentRunner,
        interval: float,
    ) -> None:
        self._registry = registry
        self._sessionmaker = sessionmaker
        self._runner = runner
        self._interval = interval

    async def _handle(self, store_id: uuid.UUID, port: RetailPort, event: BotOutboxItem) -> None:
        status = event.payload["event"]["to_status"]
        order = BotOrder.model_validate(event.payload["order"])
        catalogue: BotCatalogue | None = None
        if status in ("returned", "packed"):
            catalogue = await port.catalogue()
        async with self._sessionmaker() as db, db.begin():
            conv = await touch(db, store_id=store_id, phone=event.customer_phone, now=utc_now())
            seed: list[CartLine] = []
            if status == "returned":
                assert catalogue is not None
                seed = seed_from_order(order, catalogue)
                msgs: list[Outgoing] = [returned_message(order, seed)]
            else:
                units = {str(p.id): p.base_unit for p in catalogue.products} if catalogue else {}
                msgs = render(event, units)
            if not msgs:
                return
            fresh = await record_out(
                db,
                conv,
                msgs,
                status="pending",
                outbox_event_id=event.id,
                connection_id=event.whatsapp_connection_id,
            )
            if fresh and status == "returned":
                await start_new_thread(db, conv)
                conv.seed_cart = [line.to_dict() for line in seed] or None

    async def _run_store(self, store_id: uuid.UUID) -> int:
        port = self._registry.port(store_id)
        events = await port.outbox()
        done: list[int] = []
        try:
            for event in events:
                await self._handle(store_id, port, event)
                done.append(event.id)
        finally:
            if done:
                await port.ack(done)
        return len(done)

    async def run_once(self) -> int:
        handled = 0
        for store_id in self._registry.store_ids():
            try:
                handled += await self._run_store(store_id)
            except Exception:
                logger.exception("outbox poll failed for store %s", store_id)
        return handled

    async def run_forever(self) -> None:
        while True:
            try:
                await self.run_once()
            except Exception:
                logger.exception("outbox tick failed")
            await asyncio.sleep(self._interval)
