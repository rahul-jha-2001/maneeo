import uuid
from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field, field_validator, model_validator


class PackStockReceiptInput(BaseModel):
    kind: Literal["pack"]
    selling_option_id: uuid.UUID
    pack_count: int = Field(gt=0)
    total_cost_paise: int = Field(ge=0)
    selling_price_paise: int = Field(ge=0)


class CustomStockReceiptInput(BaseModel):
    kind: Literal["custom"]
    # JSON string, parsed with Decimal; never binary floating point.
    input_quantity: str = Field(min_length=1, max_length=32)
    input_unit: Literal["piece", "gram", "kilogram", "millilitre", "litre"]
    total_cost_paise: int = Field(ge=0)
    selling_price_paise: int = Field(ge=0)


StockReceiptInput = Annotated[
    PackStockReceiptInput | CustomStockReceiptInput,
    Field(discriminator="kind"),
]


class StockAdjustmentRequest(BaseModel):
    delta_base_quantity: int | None = None
    type: Literal["addition", "correction"]
    reason: str | None = Field(default=None, max_length=255)
    receipt: StockReceiptInput | None = None

    @field_validator("reason")
    @classmethod
    def normalize_reason(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        return trimmed or None

    @model_validator(mode="after")
    def validate_rules(self) -> "StockAdjustmentRequest":
        if self.receipt is not None:
            if self.type != "addition":
                raise ValueError("Stock receipts are only allowed for addition adjustments")
            if self.delta_base_quantity is not None:
                raise ValueError("delta_base_quantity must not be provided when receipt is present")
        else:
            if self.delta_base_quantity is None:
                raise ValueError("delta_base_quantity is required when receipt is absent")
            if self.delta_base_quantity == 0:
                raise ValueError("delta_base_quantity must not be zero")
            if self.type == "correction" and not self.reason:
                raise ValueError("Stock corrections require a non-empty reason")
        return self


class LedgerEntryResponse(BaseModel):
    id: uuid.UUID
    product_id: uuid.UUID
    delta_base_quantity: int
    type: str
    reason: str | None
    bill_id: uuid.UUID | None
    created_at: datetime
    receipt_kind: Literal["pack", "custom"] | None = None
    receipt_selling_option_id: uuid.UUID | None = None
    receipt_input_quantity: str | None = None
    receipt_input_unit: str | None = None
    receipt_unit_label: str | None = None
    receipt_unit_base_quantity: int | None = None
    receipt_total_cost_paise: int | None = None
    receipt_selling_price_paise: int | None = None
    receipt_selling_price_basis_base_quantity: int | None = None
    receipt_primary_selling_option_id: uuid.UUID | None = None


class StockAdjustmentResponse(BaseModel):
    product_id: uuid.UUID
    previous_stock_base_quantity: int
    new_stock_base_quantity: int
    ledger_entry: LedgerEntryResponse
