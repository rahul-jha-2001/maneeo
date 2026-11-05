"""Pydantic mirrors of the backend's bot schemas (spec §6).

Field names are exactly the backend's. These models are built by ManeeoClient
from JSON responses, and PlaceOrder is sent as a request body.
"""

import uuid
from datetime import datetime
from typing import Any, Literal, Protocol

from pydantic import BaseModel, Field, NonNegativeInt


class BotStore(BaseModel):
    store_id: uuid.UUID
    name: str


class BotOption(BaseModel):
    id: uuid.UUID
    label: str
    kind: str
    price_paise: int
    base_units_per_input_unit: int
    priced_base_quantity: int


class BotProduct(BaseModel):
    id: uuid.UUID
    name: str
    base_unit: str
    available_base_quantity: int
    options: list[BotOption]


class BotCatalogue(BaseModel):
    catalog_revision: int
    stock_revision: int
    products: list[BotProduct]


class BotCustomer(BaseModel):
    phone: str
    name: str | None
    last_delivery_address: str | None


class BotOrderLine(BaseModel):
    product_id: uuid.UUID
    selling_option_id: uuid.UUID
    product_name: str
    selling_option_label: str
    base_quantity: int
    packed_base_quantity: int | None
    line_total_paise: int


class BotOrder(BaseModel):
    id: uuid.UUID
    number: int
    status: str
    fulfilment: str
    delivery_address: str | None
    status_reason: str | None
    placed_total_paise: int
    bill_total_paise: int | None
    created_at: datetime
    lines: list[BotOrderLine]


class PlaceLine(BaseModel):
    product_id: uuid.UUID
    selling_option_id: uuid.UUID
    base_quantity: int


class PlaceOrder(BaseModel):
    customer_phone: str
    customer_name: str | None = None
    fulfilment: Literal["pickup", "delivery"]
    delivery_address: str | None = Field(None, max_length=500)
    conversation_id: uuid.UUID | None = None
    expected_total_paise: NonNegativeInt
    lines: list[PlaceLine]


class OutboxEvent(BaseModel):
    id: int
    order_id: uuid.UUID
    customer_phone: str
    kind: str
    payload: dict[str, Any]
    created_at: datetime


class OrderApi(Protocol):
    """The part of the backend the graph uses."""

    async def place_order(self, order: PlaceOrder, idempotency_key: uuid.UUID) -> BotOrder: ...

    async def customer_orders(
        self, phone: str, state: Literal["open", "past"]
    ) -> list[BotOrder]: ...
