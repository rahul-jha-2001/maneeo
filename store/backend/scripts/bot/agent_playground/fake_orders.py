"""An in-memory RetailPort so the playground's order step works offline.

Lives with the scripts, not in tests/: the scripts must run without the test tree.
"""

import uuid
from datetime import UTC, datetime
from typing import Literal

from src.bot.retail.schemas import (
    BotCatalogue,
    BotCustomer,
    BotOrder,
    BotOrderLine,
    BotOutboxItem,
    BotPlaceOrderRequest,
)


class OfflineOrders:
    """Orders only: the playground passes its own catalogue to the agent directly."""

    def __init__(self, store_name: str = "Playground Store") -> None:
        self.store_id = uuid.uuid5(uuid.NAMESPACE_URL, "agent-playground")
        self._store_name = store_name
        self._by_key: dict[uuid.UUID, BotOrder] = {}

    async def store_name(self) -> str:
        return self._store_name

    async def catalogue(self) -> BotCatalogue:
        return BotCatalogue(catalog_revision=0, stock_revision=0, products=[])

    async def customer(self, phone: str) -> BotCustomer:
        return BotCustomer(phone=phone, name=None, last_delivery_address=None)

    async def place_order(
        self,
        order: BotPlaceOrderRequest,
        idempotency_key: uuid.UUID,
        *,
        whatsapp_connection_id: uuid.UUID | None = None,
    ) -> BotOrder:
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

    async def outbox(self, limit: int = 50) -> list[BotOutboxItem]:
        return []

    async def ack(self, ids: list[int]) -> int:
        return 0

    async def drain(self) -> None:
        return None
