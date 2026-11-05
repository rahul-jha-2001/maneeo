import re
from dataclasses import dataclass
from decimal import Decimal
from typing import Literal

_UNIT_ALIASES = {
    "kg": "kg", "kgs": "kg", "kilo": "kg", "kilos": "kg", "kilogram": "kg",
    "g": "g", "gm": "g", "gms": "g", "gram": "g", "grams": "g",
    "l": "l", "ltr": "l", "litre": "l", "litres": "l", "liter": "l", "liters": "l",
    "ml": "ml",
    "pc": "pc", "pcs": "pc", "piece": "pc", "pieces": "pc",
    "packet": "pc", "packets": "pc", "pack": "pc",
}  # fmt: skip
_UNITS = "|".join(sorted(_UNIT_ALIASES, key=len, reverse=True))
_NUM = r"(\d+(?:\.\d+)?)"
_LEADING = re.compile(rf"^{_NUM}\s*(?:({_UNITS})\b)?\s*(?:of\s+)?(.+)$", re.IGNORECASE)
_TRAILING = re.compile(rf"^(.+?)\s+{_NUM}\s*(?:({_UNITS})\b)?$", re.IGNORECASE)
_SPLIT = re.compile(r"[,\n;]|\s+and\s+|\s+aur\s+", re.IGNORECASE)


@dataclass(frozen=True)
class ParsedItem:
    text: str
    quantity: Decimal | None
    unit: str | None
    action: Literal["add", "set", "increase", "decrease", "remove"] = "add"
    line: int | None = None  # the cart line set / increase / decrease / remove applies to


def _parse_one(chunk: str) -> ParsedItem | None:
    chunk = chunk.strip(" \t.-")
    if not chunk:
        return None
    if m := _LEADING.match(chunk):
        qty, unit, name = m.groups()
    elif m := _TRAILING.match(chunk):
        name, qty, unit = m.groups()
    else:
        return ParsedItem(chunk.lower(), None, None)
    return ParsedItem(
        name.strip().lower(), Decimal(qty), _UNIT_ALIASES[unit.lower()] if unit else None
    )


def parse_order_text(text: str) -> list[ParsedItem]:
    items = (_parse_one(chunk) for chunk in _SPLIT.split(text))
    return [i for i in items if i is not None]
