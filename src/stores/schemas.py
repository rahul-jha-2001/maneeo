import uuid
from datetime import datetime

from pydantic import BaseModel


class StoreDetailResponse(BaseModel):
    id: uuid.UUID
    name: str
    currency_code: str
    created_at: datetime
