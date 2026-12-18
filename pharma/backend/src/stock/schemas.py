from datetime import date, datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field

from src.stock.models import Medicine

PRICE_FIELDS = frozenset(
    {
        "mrp_paise",
        "sale_price_paise",
        "ptr_paise",
        "ptc_paise",
        "purchase_cost_paise",
    }
)


class MedicineCreate(BaseModel):
    brand_name: str = Field(min_length=1, max_length=255)
    generic_name: str | None = Field(default=None, max_length=255)
    strength: str | None = Field(default=None, max_length=128)
    dosage_form: str | None = Field(default=None, max_length=128)
    manufacturer: str | None = Field(default=None, max_length=255)
    pack_size: str | None = Field(default=None, max_length=128)
    unit: str | None = Field(default=None, max_length=64)
    barcode: str | None = Field(default=None, max_length=128)
    mrp_paise: int | None = Field(default=None, ge=0)
    sale_price_paise: int | None = Field(default=None, ge=0)
    ptr_paise: int | None = Field(default=None, ge=0)
    ptc_paise: int | None = Field(default=None, ge=0)
    purchase_cost_paise: int | None = Field(default=None, ge=0)


class MedicineUpdate(BaseModel):
    brand_name: str | None = Field(default=None, min_length=1, max_length=255)
    generic_name: str | None = Field(default=None, max_length=255)
    strength: str | None = Field(default=None, max_length=128)
    dosage_form: str | None = Field(default=None, max_length=128)
    manufacturer: str | None = Field(default=None, max_length=255)
    pack_size: str | None = Field(default=None, max_length=128)
    unit: str | None = Field(default=None, max_length=64)
    barcode: str | None = Field(default=None, max_length=128)
    mrp_paise: int | None = Field(default=None, ge=0)
    sale_price_paise: int | None = Field(default=None, ge=0)
    ptr_paise: int | None = Field(default=None, ge=0)
    ptc_paise: int | None = Field(default=None, ge=0)
    purchase_cost_paise: int | None = Field(default=None, ge=0)
    is_active: bool | None = None


class MedicineResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    premises_id: UUID
    brand_name: str
    generic_name: str | None
    strength: str | None
    dosage_form: str | None
    manufacturer: str | None
    pack_size: str | None
    unit: str | None
    barcode: str | None
    on_hand: int | None
    mrp_paise: int | None
    sale_price_paise: int | None
    ptr_paise: int | None
    ptc_paise: int | None
    purchase_cost_paise: int | None
    price_effective_from: date | None
    price_source: str | None
    is_active: bool
    warnings: list[str]
    created_at: datetime
    updated_at: datetime


class MedicineListResponse(BaseModel):
    items: list[MedicineResponse]
    total: int
    limit: int
    offset: int


def medicine_warnings(med: Medicine) -> list[str]:
    warnings: list[str] = []
    if (
        med.sale_price_paise is not None
        and med.mrp_paise is not None
        and med.sale_price_paise > med.mrp_paise
    ):
        warnings.append("sale_price_above_mrp")
    return warnings


def to_medicine_response(med: Medicine) -> MedicineResponse:
    return MedicineResponse(
        id=med.id,
        premises_id=med.premises_id,
        brand_name=med.brand_name,
        generic_name=med.generic_name,
        strength=med.strength,
        dosage_form=med.dosage_form,
        manufacturer=med.manufacturer,
        pack_size=med.pack_size,
        unit=med.unit,
        barcode=med.barcode,
        on_hand=med.on_hand,
        mrp_paise=med.mrp_paise,
        sale_price_paise=med.sale_price_paise,
        ptr_paise=med.ptr_paise,
        ptc_paise=med.ptc_paise,
        purchase_cost_paise=med.purchase_cost_paise,
        price_effective_from=med.price_effective_from,
        price_source=med.price_source,
        is_active=med.is_active,
        warnings=medicine_warnings(med),
        created_at=med.created_at,
        updated_at=med.updated_at,
    )
