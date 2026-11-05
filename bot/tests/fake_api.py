"""An in-memory OrderApi for graph tests."""

import uuid
from datetime import UTC, datetime
from typing import Any, Literal

from maneeo_bot.api_types import BotOrder, BotOrderLine, PlaceOrder
from maneeo_bot.client import BackendUnavailable, BotApiError, OrderTotalChanged


class FakeOrderApi:
    def __init__(self) -> None:
        self.calls: list[tuple[PlaceOrder, uuid.UUID]] = []
        self.orders: dict[uuid.UUID, BotOrder] = {}
        self.open_orders: list[BotOrder] = []
        self.past_orders: list[BotOrder] = []
        self._changed: tuple[int, list[dict[str, Any]]] | None = None
        self.down = False
        self.reject: BotApiError | None = None

    def change_total_once(self, total_paise: int, lines: list[dict[str, Any]]) -> None:
        self._changed = (total_paise, lines)

    async def place_order(self, order: PlaceOrder, idempotency_key: uuid.UUID) -> BotOrder:
        if self.down:
            raise BackendUnavailable("down")
        self.calls.append((order, idempotency_key))
        if self.reject is not None:
            raise self.reject
        if self._changed is not None:
            total, lines = self._changed
            self._changed = None
            raise OrderTotalChanged(total_paise=total, lines=lines)
        if idempotency_key in self.orders:
            return self.orders[idempotency_key]
        placed = BotOrder(
            id=uuid.uuid4(),
            number=len(self.orders) + 1,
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
        self.orders[idempotency_key] = placed
        return placed

    async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]:
        if self.down:
            raise BackendUnavailable("down")
        return list(self.open_orders if state == "open" else self.past_orders)
