import uuid

from pydantic import BaseModel


class ProductMatchItem(BaseModel):
    product_id: uuid.UUID
    name: str
    primary_image_id: uuid.UUID | None = None
    score: float


class ProductMatchResponse(BaseModel):
    model_id: str
    matches: list[ProductMatchItem]
