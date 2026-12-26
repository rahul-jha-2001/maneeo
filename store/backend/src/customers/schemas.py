import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class CustomerInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    phone_number: str
    display_name: str = Field(min_length=1, max_length=120)


class CustomerResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    phone_number: str
    display_name: str


class CustomerSummaryResponse(BaseModel):
    id: uuid.UUID
    phone_number: str
    display_name: str
    outstanding_credit_paise: int
    outstanding_bill_count: int
    overdue_credit_paise: int
    overdue_bill_count: int
    last_purchase_at: datetime | None = None


class CustomerListResponse(BaseModel):
    items: list[CustomerSummaryResponse]
    next_cursor: str | None = None
