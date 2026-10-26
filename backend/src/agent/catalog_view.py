import uuid
from dataclasses import dataclass


@dataclass(frozen=True)
class OptionView:
    id: uuid.UUID
    label: str
    price_paise: int


@dataclass(frozen=True)
class ProductView:
    id: uuid.UUID
    name: str
    in_stock: bool
    options: tuple[OptionView, ...]
