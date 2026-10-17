import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel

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
