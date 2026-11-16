import uuid
from datetime import date, datetime
from typing import Annotated, Any, Literal

from pydantic import BaseModel, ConfigDict, Field, PositiveInt, field_validator


class PlaceOrderLine(BaseModel):
    product_id: uuid.UUID
    selling_option_id: uuid.UUID
    base_quantity: PositiveInt


class PlaceOrderRequest(BaseModel):
    customer_phone: str
    customer_name: str
    fulfilment: Literal["pickup", "delivery"]
    delivery_address: str | None = Field(None, max_length=500)
    conversation_id: uuid.UUID | None = None
    lines: list[PlaceOrderLine]


class OrderLineCustomer(BaseModel):
    id: uuid.UUID
    phone_number: str
    display_name: str


class OrderLineResponse(BaseModel):
    id: uuid.UUID
    product_id: uuid.UUID
    product_name: str
    selling_option_id: uuid.UUID
    selling_option_label: str
    selling_option_kind: str
    product_base_unit: str
    base_units_per_input_unit: int
    base_quantity: int
    unit_price_paise: int
    priced_base_quantity: int
    line_total_paise: int
    packed_base_quantity: int | None = None
    confirmed_by: str | None = None
    available_base_quantity: int = 0


class OrderEventResponse(BaseModel):
    from_status: str | None = None
    to_status: str
    action: str
    actor_user_id: uuid.UUID | None = None
    actor_name: str | None = None
    remark: str | None = None
    created_at: datetime


class OrderResponse(BaseModel):
    id: uuid.UUID
    number: int
    status: str
    fulfilment: str
    delivery_address: str | None = None
    payment_method: str
    customer: OrderLineCustomer
    placed_total_paise: int
    bill_id: uuid.UUID | None = None
    bill_total_paise: int | None = None
    settlement_method: str | None = None
    settlement_status: str | None = None
    status_reason: str | None = None
    version: int
    created_at: datetime
    updated_at: datetime
    lines: list[OrderLineResponse] = Field(default_factory=list)
    events: list[OrderEventResponse] = Field(default_factory=list)
    shortages: list["Shortage"] = Field(default_factory=list)


class OrderSummary(BaseModel):
    id: uuid.UUID
    number: int
    status: str
    fulfilment: str
    delivery_address: str | None = None
    payment_method: str
    customer: OrderLineCustomer
    placed_total_paise: int
    bill_id: uuid.UUID | None = None
    bill_total_paise: int | None = None
    settlement_method: str | None = None
    settlement_status: str | None = None
    status_reason: str | None = None
    version: int
    created_at: datetime
    updated_at: datetime
    line_count: int = 0


class OrderListResponse(BaseModel):
    items: list[OrderSummary]
    next_cursor: str | None = None


class Shortage(BaseModel):
    product_id: uuid.UUID
    product_name: str
    required: int
    available: int


class RemarkRequest(BaseModel):
    remark: str

    @field_validator("remark")
    @classmethod
    def _trim(cls, v: str) -> str:
        v = v.strip()
        if not v or len(v) > 500:
            raise ValueError("remark must be 1-500 chars after trim")
        return v


class PackLine(BaseModel):
    order_line_id: uuid.UUID
    packed_base_quantity: int = Field(ge=0)
    confirmed_by: Literal["scan", "photo", "manual"] | None = None


class PayOrderRequestCash(BaseModel):
    model_config = ConfigDict(extra="forbid")
    method: Literal["cash"]
    amount_tendered_paise: int = Field(ge=0)


class PayOrderRequestUpi(BaseModel):
    model_config = ConfigDict(extra="forbid")
    method: Literal["upi"]
    upi_reference: str = Field(min_length=1, max_length=100)

    @field_validator("upi_reference", mode="before")
    @classmethod
    def validate_upi_reference(cls, v: Any) -> Any:
        if isinstance(v, str):
            trimmed = v.strip()
            if not trimmed:
                raise ValueError("upi_reference cannot be blank or whitespace only")
            return trimmed
        return v


class PayOrderRequestCredit(BaseModel):
    model_config = ConfigDict(extra="forbid")
    method: Literal["credit"]
    credit_due_date: date | None = None
    note: str | None = Field(default=None, max_length=500)


PayOrderRequest = Annotated[
    PayOrderRequestCash | PayOrderRequestUpi | PayOrderRequestCredit,
    Field(discriminator="method"),
]


class PackRequest(BaseModel):
    lines: list[PackLine]
