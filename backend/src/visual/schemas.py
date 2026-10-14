import uuid

from pydantic import BaseModel


class ProductMatchItem(BaseModel):
    product_id: uuid.UUID
    score: float


class ProductMatchResponse(BaseModel):
    model_id: str
    matches: list[ProductMatchItem]
