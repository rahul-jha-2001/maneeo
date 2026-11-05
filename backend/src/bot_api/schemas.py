import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator


class CreateBotKeyRequest(BaseModel):
    label: str = Field(min_length=1, max_length=60)

    @field_validator("label", mode="before")
    @classmethod
    def strip_label(cls, value: str) -> str:
        return value.strip() if isinstance(value, str) else value


class CreatedBotKey(BaseModel):
    id: uuid.UUID
    key: str
    key_prefix: str
    label: str
    created_at: datetime


class BotKeyInfo(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    key_prefix: str
    label: str
    created_at: datetime
    last_used_at: datetime | None
    revoked_at: datetime | None


class BotKeyList(BaseModel):
    keys: list[BotKeyInfo]


class BotStore(BaseModel):
    store_id: uuid.UUID
    name: str


class BotOption(BaseModel):
    id: uuid.UUID
    label: str
    kind: str
    price_paise: int
    base_units_per_input_unit: int
    priced_base_quantity: int


class BotProduct(BaseModel):
    id: uuid.UUID
    name: str
    base_unit: str
    available_base_quantity: int
    options: list[BotOption]


class BotCatalogue(BaseModel):
    catalog_revision: int
    stock_revision: int
    products: list[BotProduct]
