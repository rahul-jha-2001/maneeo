import uuid
from dataclasses import dataclass
from typing import Literal


@dataclass(frozen=True)
class OptionView:
    id: uuid.UUID
    label: str
    price_paise: int
    # As on SellingOption: "fixed" is a pack of base_units_per_input_unit base units;
    # "measured" is loose, priced at price_paise per priced_base_quantity base units.
    kind: Literal["fixed", "measured"] = "fixed"
    base_units_per_input_unit: int = 1
    priced_base_quantity: int = 1


@dataclass(frozen=True)
class ProductView:
    id: uuid.UUID
    name: str
    in_stock: bool
    options: tuple[OptionView, ...]
    base_unit: Literal["piece", "gram", "millilitre"] = "piece"
    # Base units the customer can still take. None means unlimited, which keeps
    # the playground and the existing tests unchanged.
    available_base_quantity: int | None = None
