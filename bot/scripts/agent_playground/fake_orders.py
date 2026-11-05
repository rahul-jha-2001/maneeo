"""An in-memory OrderApi so the playground's order step works offline."""

import uuid
from datetime import UTC, datetime
from typing import Literal

from maneeo_bot.api_types import BotOrder, BotOrderLine, PlaceOrder


class OfflineOrders:
    def __init__(self) -> None:
        self._by_key: dict[uuid.UUID, BotOrder] = {}

    async def place_order(self, order: PlaceOrder, idempotency_key: uuid.UUID) -> BotOrder:
        if idempotency_key in self._by_key:
            return self._by_key[idempotency_key]
        placed = BotOrder(
            id=uuid.uuid4(),
            number=len(self._by_key) + 1,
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
        self._by_key[idempotency_key] = placed
        return placed

    async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]:
        orders = list(self._by_key.values())
        return orders if state == "open" else []
