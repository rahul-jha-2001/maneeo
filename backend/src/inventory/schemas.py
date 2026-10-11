import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator


class StockAdjustmentRequest(BaseModel):
    delta_base_quantity: int = Field(..., description="Signed quantity change")
    type: Literal["addition", "correction"]
    reason: str | None = Field(default=None, max_length=255)

    @field_validator("reason")
    @classmethod
    def normalize_reason(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        return trimmed or None

    @model_validator(mode="after")
    def validate_rules(self) -> "StockAdjustmentRequest":
        if self.delta_base_quantity == 0:
            raise ValueError("delta_base_quantity must not be zero")
        if self.delta_base_quantity < 0 and not self.reason:
            raise ValueError("Negative stock corrections require a non-empty reason")
        return self


class LedgerEntryResponse(BaseModel):
    id: uuid.UUID
    product_id: uuid.UUID
    delta_base_quantity: int
    type: str
    reason: str | None
    bill_id: uuid.UUID | None
    created_at: datetime


class StockAdjustmentResponse(BaseModel):
    product_id: uuid.UUID
    previous_stock_base_quantity: int
    new_stock_base_quantity: int
    ledger_entry: LedgerEntryResponse
