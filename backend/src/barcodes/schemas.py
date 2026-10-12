import uuid
from datetime import datetime
from typing import Annotated, Literal

from pydantic import BaseModel, Field

from src.catalog.schemas import ProductResponse


class CatalogSuggestion(BaseModel):
    catalog_entry_id: uuid.UUID
    code: str
    suggested_name: str
    brand: str | None = None
    suggested_category: str | None = None
    net_content_value: int | None = None
    net_content_unit: Literal["gram", "millilitre", "piece"] | None = None
    source: str
    confidence: Literal["high", "medium", "low"]
    last_verified_at: datetime | None = None


class StoreAssignmentResolution(BaseModel):
    resolution: Literal["store_assignment"] = "store_assignment"
    product: ProductResponse
    selling_option_id: uuid.UUID | None = None


class CatalogSuggestionResolution(BaseModel):
    resolution: Literal["catalog_suggestion"] = "catalog_suggestion"
    suggestion: CatalogSuggestion


class UnknownResolution(BaseModel):
    resolution: Literal["unknown"] = "unknown"


BarcodeResolution = Annotated[
    StoreAssignmentResolution | CatalogSuggestionResolution | UnknownResolution,
    Field(discriminator="resolution"),
]
