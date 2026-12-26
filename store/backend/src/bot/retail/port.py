"""Store-bound retail operations used by the bot."""

import uuid
from typing import Any, Literal, Protocol

from src.bot.retail.schemas import (
    BotCatalogue,
    BotCustomer,
    BotOrder,
    BotOutboxItem,
    BotPlaceOrderRequest,
)


class RetailUnavailable(Exception):
    """Retail operations are temporarily unavailable."""


class RetailRefused(Exception):
    def __init__(self, *, code: str, details: dict[str, Any] | None = None) -> None:
        super().__init__(code)
        self.code = code
        self.details = details if details is not None else {}


class OrderTotalChanged(RetailRefused):
    def __init__(self, *, total_paise: int, lines: list[dict[str, Any]]) -> None:
        super().__init__(
            code="order_total_changed", details={"total_paise": total_paise, "lines": lines}
        )
        self.total_paise = total_paise
        self.lines = lines


class RetailPort(Protocol):
    store_id: uuid.UUID

    async def store_name(self) -> str: ...
    async def catalogue(self) -> BotCatalogue: ...
    async def customer(self, phone: str) -> BotCustomer: ...
    async def customer_orders(
        self, phone: str, state: Literal["open", "past"]
    ) -> list[BotOrder]: ...
    async def place_order(
        self,
        order: BotPlaceOrderRequest,
        idempotency_key: uuid.UUID,
        *,
        whatsapp_connection_id: uuid.UUID | None = None,
    ) -> BotOrder: ...
    async def outbox(self, limit: int = 50) -> list[BotOutboxItem]: ...
    async def ack(self, ids: list[int]) -> int: ...
    async def drain(self) -> None:
        """Wait for background work started by this port (call after the last request)."""
        ...
