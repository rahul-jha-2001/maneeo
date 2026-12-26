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
    "pudiya": "pc", "thaili": "pc", "dabba": "pc", "botal": "pc", "bottle": "pc",
    "nag": "pc", "gaddi": "pc", "guchha": "pc",
    "rs": "rs", "rupaye": "rs", "rupay": "rs", "rupee": "rs", "rupees": "rs", "rupiya": "rs",
}  # fmt: skip
_OF = re.compile(r"^(?:ka|ki|ke)\s+", re.IGNORECASE)  # "20 rupaye ki mirchi"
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
    action: Literal["add", "set", "increase", "decrease", "remove", "ask"] = "add"
    line: int | None = None  # the cart line set / increase / decrease / remove applies to
    # From a catalogue-grounded parse (ids are checked against the catalogue):
    product_id: str | None = None  # the catalogue product the customer means
    option_id: str | None = None  # the size, only when the customer named it
    # for an ask: the catalogue products that answer it; for an add with no product_id:
    # the products the model could not choose between
    matches: tuple[str, ...] = ()
    # The model read this item against the catalogue, so no product_id and no matches
    # means the shop does not sell it. False only for the plain parser (tests).
    checked: bool = False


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
    unit = _UNIT_ALIASES[unit.lower()] if unit else None
    name = name.strip().lower()
    if _OF.match(name):  # "20 ki mirchi": a number then ka / ki / ke is money
        name = _OF.sub("", name)
        unit = unit or "rs"
    return ParsedItem(name, Decimal(qty), unit)


def parse_order_text(text: str) -> list[ParsedItem]:
    items = (_parse_one(chunk) for chunk in _SPLIT.split(text))
    return [i for i in items if i is not None]
