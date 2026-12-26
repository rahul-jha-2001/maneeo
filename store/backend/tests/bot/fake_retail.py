"""In-memory retail port for bot tests."""

import uuid
from datetime import UTC, datetime
from typing import Any, Literal

from src.bot.agent.parser import ParsedItem, parse_order_text
from src.bot.retail.port import OrderTotalChanged, RetailRefused, RetailUnavailable
from src.bot.retail.schemas import (
    BotCatalogue,
    BotCustomer,
    BotOrder,
    BotOrderLine,
    BotOutboxItem,
    BotPlaceOrderRequest,
)


class FakeRetail:
    def __init__(self, store_id: uuid.UUID, name: str = "Sharma Store") -> None:
        self.store_id = store_id
        self.name = name
        self.products: list[dict[str, Any]] = []
        self.events: list[dict[str, Any]] = []
        self.acked: list[int] = []
        self.customer_data: dict[str, Any] = {
            "phone": "",
            "name": None,
            "last_delivery_address": None,
        }
        self.outbox_fails = False
        self.calls: list[tuple[BotPlaceOrderRequest, uuid.UUID]] = []
        self.placed: dict[uuid.UUID, BotOrder] = {}
        self.open_orders: list[BotOrder] = []
        self.past_orders: list[BotOrder] = []
        self._changed: tuple[int, list[dict[str, Any]]] | None = None
        self.down = False
        self.reject: RetailRefused | None = None

    def change_total_once(self, total_paise: int, lines: list[dict[str, Any]]) -> None:
        self._changed = (total_paise, lines)

    async def place_order(
        self,
        order: BotPlaceOrderRequest,
        idempotency_key: uuid.UUID,
        *,
        whatsapp_connection_id: uuid.UUID | None = None,
    ) -> BotOrder:
        if self.down:
            raise RetailUnavailable("down")
        self.calls.append((order, idempotency_key))
        if self.reject is not None:
            raise self.reject
        if self._changed is not None:
            total, lines = self._changed
            self._changed = None
            raise OrderTotalChanged(total_paise=total, lines=lines)
        if idempotency_key in self.placed:
            return self.placed[idempotency_key]
        placed = BotOrder(
            id=uuid.uuid4(),
            number=len(self.placed) + 1,
            status="placed",
            fulfilment=order.fulfilment,
            delivery_address=order.delivery_address,
            status_reason=None,
            placed_total_paise=order.expected_total_paise,
            bill_total_paise=None,
            created_at=datetime.now(UTC),
            lines=[
                BotOrderLine(
                    product_id=line.product_id,
                    selling_option_id=line.selling_option_id,
                    product_name="",
                    selling_option_label="",
                    base_quantity=line.base_quantity,
                    packed_base_quantity=None,
                    line_total_paise=0,
                )
                for line in order.lines
            ],
        )
        self.placed[idempotency_key] = placed
        return placed

    async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]:
        if self.down:
            raise RetailUnavailable("down")
        return list(self.open_orders if state == "open" else self.past_orders)

    def add_product(self, name: str, price_paise: int, available: int = 100000) -> dict[str, Any]:
        product = {
            "id": str(uuid.uuid4()),
            "name": name,
            "base_unit": "gram",
            "available_base_quantity": available,
            "options": [
                {
                    "id": str(uuid.uuid4()),
                    "label": "1 kg",
                    "kind": "fixed",
                    "price_paise": price_paise,
                    "base_units_per_input_unit": 1000,
                    "priced_base_quantity": 1000,
                }
            ],
        }
        self.products.append(product)
        return product

    async def store_name(self) -> str:
        if self.down:
            raise RetailUnavailable("down")
        return self.name

    async def catalogue(self) -> BotCatalogue:
        if self.down:
            raise RetailUnavailable("down")
        return BotCatalogue.model_validate(
            {"catalog_revision": 1, "stock_revision": 1, "products": self.products}
        )

    async def customer(self, phone: str) -> BotCustomer:
        if self.down:
            raise RetailUnavailable("down")
        return BotCustomer.model_validate({**self.customer_data, "phone": phone})

    async def outbox(self, limit: int = 50) -> list[BotOutboxItem]:
        if self.down or self.outbox_fails:
            raise RetailUnavailable("down")
        return [BotOutboxItem.model_validate(event) for event in self.events[:limit]]

    async def ack(self, ids: list[int]) -> int:
        if self.down:
            raise RetailUnavailable("down")
        self.acked.extend(ids)
        previous_count = len(self.events)
        self.events = [event for event in self.events if event["id"] not in ids]
        return previous_count - len(self.events)

    async def drain(self) -> None:
        return None


async def plain_understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
    """Stands in for the model in tests: the plain word parser, with no catalogue check,
    so items are found by name. Production has no such fallback."""
    return parse_order_text(text)
