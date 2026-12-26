import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict


class ProductImageResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    product_id: uuid.UUID
    position: int
    width: int
    height: int
    byte_size: int
    content_type: str
    created_at: datetime


class ProductImageListResponse(BaseModel):
    items: list[ProductImageResponse]


class ReorderImagesRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    image_ids: list[uuid.UUID]
