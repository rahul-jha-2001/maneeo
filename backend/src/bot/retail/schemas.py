import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, NonNegativeInt, PositiveInt, field_validator


class CreateBotKeyRequest(BaseModel):
    label: str = Field(min_length=1, max_length=60)

    @field_validator("label", mode="before")
    @classmethod
    def strip_label(cls, value: str) -> str:
        return value.strip() if isinstance(value, str) else value


class CreatedBotKey(BaseModel):
    id: uuid.UUID
    key: str
    key_prefix: str
    label: str
    created_at: datetime


class BotKeyInfo(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    key_prefix: str
    label: str
    created_at: datetime
    last_used_at: datetime | None
    revoked_at: datetime | None


class BotKeyList(BaseModel):
    keys: list[BotKeyInfo]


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


class BotOrderList(BaseModel):
    orders: list[BotOrder]


class BotPlaceOrderLine(BaseModel):
    """One order line as the bot sends it.

    Same fields as src.orders.schemas.PlaceOrderLine, defined here so the bot contract
    (and the agent, which imports it) never loads the orders package.
    """

    product_id: uuid.UUID
    selling_option_id: uuid.UUID
    base_quantity: PositiveInt


class BotPlaceOrderRequest(BaseModel):
    customer_phone: str
    customer_name: str | None = None
    fulfilment: Literal["pickup", "delivery"]
    delivery_address: str | None = Field(None, max_length=500)
    conversation_id: uuid.UUID | None = None
    expected_total_paise: NonNegativeInt
    lines: list[BotPlaceOrderLine]


class BotOutboxItem(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    order_id: uuid.UUID
    customer_phone: str
    kind: str
    payload: dict[str, Any]
    created_at: datetime


class BotOutbox(BaseModel):
    events: list[BotOutboxItem]


class BotOutboxAck(BaseModel):
    ids: list[int] = Field(default_factory=list, max_length=100)


class BotOutboxAckResponse(BaseModel):
    acked: int
