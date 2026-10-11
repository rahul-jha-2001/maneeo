import uuid
from datetime import datetime

from pydantic import BaseModel, Field, field_validator, model_validator


def _validate_unique_option_ids(options: list["SellingOptionInput"]) -> None:
    option_ids = [option.id for option in options if option.id is not None]
    if len(option_ids) != len(set(option_ids)):
        raise ValueError("selling option IDs must be unique within a product")


class SellingOptionInput(BaseModel):
    id: uuid.UUID | None = None
    label: str = Field(..., min_length=1, max_length=100)
    base_units_per_input_unit: int = Field(..., gt=0)
    price_paise: int = Field(..., ge=0)
    priced_base_quantity: int = Field(..., gt=0)
    sort_order: int = Field(default=0, ge=0)

    @field_validator("label")
    @classmethod
    def normalize_label(cls, value: str) -> str:
        trimmed = value.strip()
        if not trimmed:
            raise ValueError("label cannot be blank")
        return trimmed


class SellingOptionResponse(BaseModel):
    id: uuid.UUID
    label: str
    base_units_per_input_unit: int
    price_paise: int
    priced_base_quantity: int
    sort_order: int
    version: int


class ProductCreateRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=255)
    barcode: str | None = Field(default=None, max_length=64)
    image_key: str | None = Field(default=None, max_length=255)
    category: str | None = Field(default=None, max_length=100)
    cost_price_paise: int = Field(default=0, ge=0)
    default_selling_price_paise: int = Field(default=0, ge=0)
    base_unit: str = Field(..., pattern="^(piece|gram|millilitre)$")
    opening_stock_base_quantity: int = Field(default=0, ge=0)
    low_stock_threshold: int | None = Field(default=None, ge=0)
    selling_options: list[SellingOptionInput] = Field(..., min_length=1)

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        trimmed = value.strip()
        if not trimmed:
            raise ValueError("name cannot be blank")
        return trimmed

    @model_validator(mode="after")
    def validate_selling_option_ids(self) -> "ProductCreateRequest":
        _validate_unique_option_ids(self.selling_options)
        return self


class ProductUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=255)
    barcode: str | None = Field(default=None, max_length=64)
    image_key: str | None = Field(default=None, max_length=255)
    category: str | None = Field(default=None, max_length=100)
    cost_price_paise: int | None = Field(default=None, ge=0)
    default_selling_price_paise: int | None = Field(default=None, ge=0)
    base_unit: str | None = Field(default=None, pattern="^(piece|gram|millilitre)$")
    low_stock_threshold: int | None = Field(default=None, ge=0)
    selling_options: list[SellingOptionInput] | None = Field(default=None, min_length=1)

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        if not trimmed:
            raise ValueError("name cannot be blank")
        return trimmed

    @model_validator(mode="after")
    def validate_selling_option_ids(self) -> "ProductUpdateRequest":
        if self.selling_options is not None:
            _validate_unique_option_ids(self.selling_options)
        return self


class ProductResponse(BaseModel):
    id: uuid.UUID
    store_id: uuid.UUID
    name: str
    barcode: str | None
    image_key: str | None
    category: str | None
    cost_price_paise: int
    default_selling_price_paise: int
    base_unit: str
    stock_base_quantity: int
    low_stock_threshold: int | None
    version: int
    selling_options: list[SellingOptionResponse]
    created_at: datetime
    updated_at: datetime


class ProductListResponse(BaseModel):
    items: list[ProductResponse]
    next_cursor: str | None = None
