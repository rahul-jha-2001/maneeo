"""Cart lines and the changes a customer can make to them, in exact base units.

Every function returns a new list and never mutates its input. Amounts are fitted to the
option (maneeo_bot.agent.amounts) before they get here, so a pack line always holds whole packs.
"""

import uuid
from dataclasses import asdict, dataclass, replace
from typing import Any

from maneeo_bot.agent.amounts import Fit, describe
from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.money import price_for_base_quantity


@dataclass(frozen=True)
class CartLine:
    line: int
    product_id: str
    option_id: str
    name: str
    option_label: str
    kind: str
    base_unit: str
    size: int  # base units in one pack (or the loose option's input unit)
    price_paise: int  # locked when added, like a bill line
    priced_base_quantity: int
    base_quantity: int

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "CartLine":
        return cls(**data)


def add_line(cart: list[CartLine], product: ProductView, fit: Fit) -> tuple[list[CartLine], int]:
    number = max((line.line for line in cart), default=0) + 1
    option = fit.option
    new = CartLine(
        line=number,
        product_id=str(product.id),
        option_id=str(option.id),
        name=product.name,
        option_label=option.label,
        kind=option.kind,
        base_unit=product.base_unit,
        size=option.base_units_per_input_unit,
        price_paise=option.price_paise,
        priced_base_quantity=option.priced_base_quantity,
        base_quantity=fit.base_quantity,
    )
    return [*cart, new], number


def _index(cart: list[CartLine], line: int) -> int:
    for i, entry in enumerate(cart):
        if entry.line == line:
            return i
    raise KeyError(line)


def set_quantity(cart: list[CartLine], line: int, base_quantity: int) -> list[CartLine]:
    if base_quantity <= 0:
        return remove_line(cart, line)
    i = _index(cart, line)
    return [*cart[:i], replace(cart[i], base_quantity=base_quantity), *cart[i + 1 :]]


def change_quantity(cart: list[CartLine], line: int, delta: int) -> list[CartLine]:
    """Add (or, with a negative delta, take away) base units; 0 or less removes the line."""
    return set_quantity(cart, line, cart[_index(cart, line)].base_quantity + delta)


def remove_line(cart: list[CartLine], line: int) -> list[CartLine]:
    i = _index(cart, line)
    return [*cart[:i], *cart[i + 1 :]]


def lines_for(cart: list[CartLine], product_id: str) -> list[CartLine]:
    return [line for line in cart if line.product_id == product_id]


def line_total(line: CartLine) -> int:
    return price_for_base_quantity(
        base_quantity=line.base_quantity,
        price_paise=line.price_paise,
        priced_base_quantity=line.priced_base_quantity,
    )


def describe_line(line: CartLine) -> str:
    option = OptionView(
        uuid.UUID(line.option_id),
        line.option_label,
        line.price_paise,
        "measured" if line.kind == "measured" else "fixed",
        line.size,
        line.priced_base_quantity,
    )
    return describe(option, line.base_unit, line.base_quantity)


def for_parser(cart: list[CartLine], last: int | None) -> list[dict[str, object]]:
    """The cart as the parser sees it: numbered lines, what they hold, and the last one touched."""
    return [
        {
            "line": line.line,
            "name": line.name,
            "option": line.option_label,
            "amount": describe_line(line),
            "last": line.line == last,
        }
        for line in cart
    ]
