import uuid
from typing import Literal

from pydantic import BaseModel


class DemoStoreSeedResponse(BaseModel):
    store_id: uuid.UUID
    action: Literal["created", "existing"]
    products_count: int
    images_count: int
    ledger_entries_count: int
    bills_count: int
    bill_lines_count: int
