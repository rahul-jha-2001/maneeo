from collections.abc import Mapping
from dataclasses import dataclass
from datetime import date
from typing import Literal

from src.publishing.rules.fields import Section

CheckCode = Literal[
    "licence_present",
    "licence_expiring",
    "pharmacist_present",
    "pharmacist_photo",
    "has_stock_items",
    "stock_fresh",
    "medicine_prices",
]


@dataclass(frozen=True)
class Check:
    code: CheckCode
    blocking: bool
    licence_forms: frozenset[str] = frozenset()
    price_fields: frozenset[str] = frozenset()


@dataclass(frozen=True)
class Rule:
    id: str
    jurisdiction: str
    pharmacy_type: str
    effective_from: date
    source_note: str
    public: Mapping[Section, frozenset[str]]
    checks: tuple[Check, ...]
    stock_display: Literal["quantity", "availability"]
    stale_after_days: int
