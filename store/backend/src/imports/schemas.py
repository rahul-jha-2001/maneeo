import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from src.catalog.schemas import SellingOptionKind


class SnapshotSellingOption(BaseModel):
    id: uuid.UUID
    product_id: uuid.UUID
    label: str = Field(min_length=1, max_length=100)
    base_units_per_input_unit: int = Field(gt=0)
    price_paise: int = Field(ge=0)
    priced_base_quantity: int = Field(gt=0)
    sort_order: int = 0
    kind: SellingOptionKind | None = None


class SnapshotProduct(BaseModel):
    id: uuid.UUID
    name: str = Field(min_length=1, max_length=255)
    barcode: str | None = Field(default=None, max_length=64)
    category: str | None = Field(default=None, max_length=100)
    cost_price_paise: int = Field(ge=0, default=0)
    cost_basis_base_quantity: int | None = Field(default=None, gt=0)
    default_selling_price_paise: int = Field(ge=0, default=0)
    base_unit: Literal["piece", "gram", "millilitre"]
    stock_base_quantity: int = Field(ge=0, default=0)
    low_stock_threshold: int | None = Field(ge=0, default=None)
    created_at: datetime | None = None
    updated_at: datetime | None = None
    version: int = Field(default=1, ge=1)


class SnapshotLedgerEntry(BaseModel):
    id: uuid.UUID
    product_id: uuid.UUID
    delta_base_quantity: int
    type: Literal["opening", "addition", "correction", "sale", "import"]
    reason: str | None = Field(default=None, max_length=255)
    bill_id: uuid.UUID | None = None
    created_at: datetime | None = None

    @model_validator(mode="after")
    def _sale_removes_stock_for_a_bill(self) -> "SnapshotLedgerEntry":
        if self.type == "sale" and (self.delta_base_quantity >= 0 or self.bill_id is None):
            raise ValueError("A sale ledger entry needs a negative delta and a bill_id")
        return self


class SnapshotBillLine(BaseModel):
    id: uuid.UUID
    bill_id: uuid.UUID
    product_id: uuid.UUID
    product_name: str = Field(min_length=1, max_length=255)
    selling_option_id: uuid.UUID
    selling_option_label: str = Field(min_length=1, max_length=100)
    selling_option_kind: Literal["measured", "fixed"] | None = None
    product_base_unit: Literal["piece", "gram", "millilitre"] | None = None
    base_units_per_input_unit: int = Field(gt=0)
    base_quantity: int = Field(gt=0)
    unit_price_paise: int = Field(ge=0)
    priced_base_quantity: int = Field(gt=0)
    line_total_paise: int = Field(ge=0)
    created_at: datetime | None = None


class SnapshotBill(BaseModel):
    id: uuid.UUID
    number: int = Field(ge=1)
    status: Literal["draft", "completed", "cancelled"]
    total_paise: int = Field(ge=0, default=0)
    version: int = Field(default=1, ge=1)
    created_at: datetime | None = None
    updated_at: datetime | None = None
    completed_at: datetime | None = None


class MobileSnapshotImportRequest(BaseModel):
    import_id: uuid.UUID
    products: list[SnapshotProduct] = Field(default_factory=list)
    selling_options: list[SnapshotSellingOption] = Field(default_factory=list)
    ledger_entries: list[SnapshotLedgerEntry] = Field(default_factory=list)
    bills: list[SnapshotBill] = Field(default_factory=list)
    bill_lines: list[SnapshotBillLine] = Field(default_factory=list)

    @model_validator(mode="before")
    @classmethod
    def map_drift_fields(cls, data: Any) -> Any:
        if isinstance(data, dict):
            if "stock_transactions" in data and "ledger_entries" not in data:
                data["ledger_entries"] = data["stock_transactions"]
        return data


class MobileSnapshotImportResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    import_id: uuid.UUID
    store_id: uuid.UUID
    products_count: int
    selling_options_count: int
    ledger_entries_count: int
    bills_count: int
    bill_lines_count: int
    imported_at: datetime
