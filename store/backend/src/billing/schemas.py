import uuid
from datetime import date, datetime
from typing import Annotated, Any, Literal

from pydantic import BaseModel, ConfigDict, Field, TypeAdapter, field_validator

from src.customers.schemas import CustomerInput, CustomerResponse


class BillLineResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    bill_id: uuid.UUID
    product_id: uuid.UUID
    product_name: str
    selling_option_id: uuid.UUID
    selling_option_label: str
    selling_option_kind: Literal["measured", "fixed"]
    product_base_unit: Literal["piece", "gram", "millilitre"]
    base_units_per_input_unit: int
    base_quantity: int
    unit_price_paise: int
    priced_base_quantity: int
    line_total_paise: int
    created_at: datetime


class TransferOwnerDeviceRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    device_id: uuid.UUID


class UpdateBillRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=80)

    def model_post_init(self, __context: object) -> None:
        if self.display_name is not None:
            trimmed = self.display_name.strip()
            self.display_name = trimmed if trimmed else None


class BillSettlementResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    store_id: uuid.UUID
    bill_id: uuid.UUID
    method: Literal["cash", "upi", "credit"]
    status: Literal["paid", "outstanding"]
    amount_due_paise: int
    amount_tendered_paise: int
    change_due_paise: int
    customer_id: uuid.UUID | None = None
    upi_confirmation: str | None = None
    upi_reference: str | None = None
    credit_due_date: date | None = None
    note: str | None = None
    recorded_by_user_id: uuid.UUID
    created_at: datetime


class BillResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    store_id: uuid.UUID
    number: int
    status: str
    display_name: str | None = None
    total_paise: int
    version: int
    creator_user_id: uuid.UUID
    owner_device_id: uuid.UUID | None = None
    last_device_sequence: int | None = None
    created_at: datetime
    updated_at: datetime
    completed_at: datetime | None = None
    lines: list[BillLineResponse] = []
    customer: CustomerResponse | None = None
    settlement: BillSettlementResponse | None = None


class BillListResponse(BaseModel):
    items: list[BillResponse]
    next_cursor: str | None = None


class AddBillLineRequest(BaseModel):
    product_id: uuid.UUID | None = None
    selling_option_id: uuid.UUID
    base_quantity: int = Field(gt=0, description="Base quantity must be positive")


class UpdateBillLineRequest(BaseModel):
    base_quantity: int = Field(ge=0, description="Base quantity (0 deletes the line)")
    selling_option_id: uuid.UUID | None = Field(
        default=None,
        description="Replace the line's selling option with another option of the same product",
    )


class CashCheckoutRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    method: Literal["cash"]
    amount_tendered_paise: int = Field(ge=0)
    customer: CustomerInput | None = None


class UpiCheckoutRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    method: Literal["upi"]
    upi_confirmation: Literal["manual"]
    upi_reference: str = Field(min_length=1, max_length=100)
    customer: CustomerInput | None = None

    @field_validator("upi_reference", mode="before")
    @classmethod
    def validate_upi_reference(cls, v: Any) -> Any:
        if isinstance(v, str):
            trimmed = v.strip()
            if not trimmed:
                raise ValueError("upi_reference cannot be blank or whitespace only")
            return trimmed
        return v


class CreditCheckoutRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    method: Literal["credit"]
    customer: CustomerInput
    credit_due_date: date | None = None
    note: str | None = Field(default=None, max_length=500)

    def model_post_init(self, __context: object) -> None:
        if self.note is not None:
            trimmed = self.note.strip()
            self.note = trimmed if trimmed else None


CheckoutRequest = Annotated[
    CashCheckoutRequest | UpiCheckoutRequest | CreditCheckoutRequest,
    Field(discriminator="method"),
]
CheckoutRequestAdapter: TypeAdapter[CheckoutRequest] = TypeAdapter(CheckoutRequest)


class BillLineCostResponse(BaseModel):
    bill_line_id: uuid.UUID
    cost_price_paise: int | None
    cost_basis_base_quantity: int | None
    line_cost_total_paise: int | None


class BillCostResponse(BaseModel):
    bill_id: uuid.UUID
    total_revenue_paise: int
    total_cost_paise: int | None
    gross_profit_paise: int | None
    lines: list[BillLineCostResponse]
