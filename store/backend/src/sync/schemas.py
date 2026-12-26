import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel

from src.catalog.schemas import SellingOptionKind

EmbeddingEncoding = Literal["float32_le_base64"]


class EmbeddingModelDescriptor(BaseModel):
    """Identifies the embedding model a device must use to interpret vectors."""

    id: str
    dimension: int
    encoding: EmbeddingEncoding


class SyncManifestResponse(BaseModel):
    """Cheap summary of per-dataset store revisions for the sync coordinator."""

    store_id: uuid.UUID
    catalog_revision: int
    stock_revision: int
    embedding_revision: int
    embedding_model: EmbeddingModelDescriptor
    generated_at: datetime


class SellingOptionSnapshot(BaseModel):
    """One selling option as cached by a device.

    Mirrors the billing product API's option payload (minus store scoping) so a
    device can issue correct ``If-Match`` mutations from the cached copy.
    """

    id: uuid.UUID
    label: str
    kind: SellingOptionKind
    base_units_per_input_unit: int
    price_paise: int
    priced_base_quantity: int
    sort_order: int
    version: int
    is_active: bool
    barcode: str | None = None


class CatalogProductSnapshot(BaseModel):
    """One product in the complete catalogue snapshot.

    Carries the billing catalogue fields but deliberately excludes
    ``stock_base_quantity`` (the stock snapshot is authoritative for stock) and
    any image or vector bytes. ``primary_image_id`` and ``image_count`` summarise
    images without transferring them.
    """

    id: uuid.UUID
    name: str
    barcode: str | None
    category: str | None
    hsn_code: str | None = None
    cost_price_paise: int
    cost_basis_base_quantity: int | None = None
    default_selling_price_paise: int
    base_unit: str
    low_stock_threshold: int | None
    version: int
    is_active: bool
    deactivated_at: datetime | None = None
    primary_image_id: uuid.UUID | None = None
    image_count: int = 0
    created_at: datetime
    updated_at: datetime
    selling_options: list[SellingOptionSnapshot]


class CatalogSnapshotResponse(BaseModel):
    """Complete catalogue dataset for one store at one dataset revision."""

    store_id: uuid.UUID
    revision: int
    products: list[CatalogProductSnapshot]


class StockSnapshotItem(BaseModel):
    """Current stock for one product, with the version needed by ``If-Match``."""

    product_id: uuid.UUID
    stock_base_quantity: int
    committed_base_quantity: int
    product_version: int
    updated_at: datetime


class StockSnapshotResponse(BaseModel):
    """Complete stock dataset for one store at one dataset revision."""

    store_id: uuid.UUID
    revision: int
    items: list[StockSnapshotItem]


class EmbeddingSnapshotItem(BaseModel):
    """One eligible image vector, encoded as little-endian Float32 Base64.

    ``vector`` is the stored ``product_images.embedding`` bytes re-encoded to
    Base64 without any rescaling or reordering, so decoding yields exactly
    ``dimension * 4`` bytes.
    """

    image_id: uuid.UUID
    product_id: uuid.UUID
    vector: str


class EmbeddingSnapshotResponse(BaseModel):
    """Complete embedding dataset for one store at one dataset revision.

    Only active, barcode-less products whose images carry a vector from
    ``model_id`` are included; a device replaces its whole local embedding set
    whenever this snapshot is fetched.
    """

    store_id: uuid.UUID
    revision: int
    model_id: str
    dimension: int
    encoding: EmbeddingEncoding
    items: list[EmbeddingSnapshotItem]
