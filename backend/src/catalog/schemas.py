import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from src.shared.errors import ValidationException

SellingOptionKind = Literal["measured", "fixed"]


def derive_option_kind(base_unit: str, is_first: bool) -> SellingOptionKind:
    return "measured" if base_unit in ("gram", "millilitre") and is_first else "fixed"


def validate_option_rules(base_unit: str, options: list[Any]) -> None:
    for opt in options:
        opt_kind = getattr(opt, "kind", None)
        base_units = getattr(opt, "base_units_per_input_unit", None)
        priced_qty = getattr(opt, "priced_base_quantity", None)
        raw_barcode = getattr(opt, "barcode", None)
        has_barcode = (
            bool(raw_barcode and raw_barcode.strip())
            if isinstance(raw_barcode, str)
            else bool(raw_barcode)
        )
        if opt_kind == "measured" and base_unit == "piece":
            raise ValidationException(
                code="invalid_selling_option",
                message="Measured selling options are not permitted on piece products",
            )
        if opt_kind == "fixed" and base_units != priced_qty:
            raise ValidationException(
                code="invalid_selling_option",
                message=(
                    "Fixed selling options require base_units_per_input_unit to match "
                    "priced_base_quantity"
                ),
            )
        if opt_kind == "measured" and has_barcode:
            raise ValidationException(
                code="invalid_selling_option",
                message="Barcode cannot be assigned to a measured selling option",
            )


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
    kind: SellingOptionKind | None = None
    barcode: str | None = Field(default=None, max_length=64)
    # Required on update for every existing option; ignored (always active) for
    # a new one, where only an explicit false is refused.
    is_active: bool | None = None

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
    kind: SellingOptionKind
    is_active: bool
    barcode: str | None = None


class ProductCreateRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=255)
    barcode: str | None = Field(default=None, max_length=64)
    catalog_entry_id: uuid.UUID | None = Field(default=None)
    image_key: str | None = Field(default=None, max_length=255)
    category: str | None = Field(default=None, max_length=100)
    hsn_code: str | None = Field(default=None, max_length=16)
    cost_price_paise: int = Field(default=0, ge=0)
    cost_basis_base_quantity: int | None = Field(default=None, gt=0)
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

    @field_validator("hsn_code")
    @classmethod
    def normalize_hsn_code(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None

    @model_validator(mode="after")
    def validate_selling_option_ids(self) -> "ProductCreateRequest":
        _validate_unique_option_ids(self.selling_options)
        if any(option.is_active is False for option in self.selling_options):
            raise ValueError("a new selling option must be active")
        return self


class ProductUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=255)
    barcode: str | None = Field(default=None, max_length=64)
    image_key: str | None = Field(default=None, max_length=255)
    category: str | None = Field(default=None, max_length=100)
    hsn_code: str | None = Field(default=None, max_length=16)
    cost_price_paise: int | None = Field(default=None, ge=0)
    cost_basis_base_quantity: int | None = Field(default=None, gt=0)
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

    @field_validator("hsn_code")
    @classmethod
    def normalize_hsn_code(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None

    @model_validator(mode="after")
    def validate_selling_option_ids(self) -> "ProductUpdateRequest":
        if self.selling_options is not None:
            _validate_unique_option_ids(self.selling_options)
        return self


class ChangeBarcodeRequest(BaseModel):
    """Deliberate replacement (or clearing) of a saved barcode.

    Without `selling_option_id` the product's own code is changed; with it,
    that fixed pack's code is changed. `code: null` clears it.
    """

    model_config = ConfigDict(extra="forbid")

    code: str | None = Field(default=None, max_length=64)
    selling_option_id: uuid.UUID | None = None


class ProductResponse(BaseModel):
    id: uuid.UUID
    store_id: uuid.UUID
    name: str
    barcode: str | None
    image_key: str | None
    category: str | None
    hsn_code: str | None = None
    cost_price_paise: int
    cost_basis_base_quantity: int | None = None
    default_selling_price_paise: int
    base_unit: str
    stock_base_quantity: int
    low_stock_threshold: int | None
    version: int
    is_active: bool = True
    deactivated_at: datetime | None = None
    primary_image_id: uuid.UUID | None = None
    image_count: int = 0
    selling_options: list[SellingOptionResponse]
    created_at: datetime
    updated_at: datetime


class ProductListResponse(BaseModel):
    items: list[ProductResponse]
    next_cursor: str | None = None
