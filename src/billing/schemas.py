import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class BillLineResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    bill_id: uuid.UUID
    product_id: uuid.UUID
    product_name: str
    selling_option_id: uuid.UUID
    selling_option_label: str
    base_units_per_input_unit: int
    base_quantity: int
    unit_price_paise: int
    priced_base_quantity: int
    line_total_paise: int
    created_at: datetime


class UpdateBillRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=80)

    def model_post_init(self, __context: object) -> None:
        if self.display_name is not None:
            trimmed = self.display_name.strip()
            self.display_name = trimmed if trimmed else None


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
    created_at: datetime
    updated_at: datetime
    completed_at: datetime | None = None
    lines: list[BillLineResponse] = []


class BillListResponse(BaseModel):
    items: list[BillResponse]
    next_cursor: str | None = None


class AddBillLineRequest(BaseModel):
    product_id: uuid.UUID | None = None
    selling_option_id: uuid.UUID
    base_quantity: int = Field(gt=0, description="Base quantity must be positive")


class UpdateBillLineRequest(BaseModel):
    base_quantity: int = Field(ge=0, description="Base quantity (0 deletes the line)")
