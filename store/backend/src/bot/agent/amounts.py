"""Fit a customer's amount ("700 g", "2 kg", "3") to what the shop actually sells.

Loose (`measured`) options take the exact amount; packs (`fixed`) take whole packs only,
as billing enforces. Anything that does not fit becomes a choice for the customer, never
a silent conversion.
"""

from dataclasses import dataclass
from decimal import Decimal
from typing import Literal

from src.bot.agent.catalog_view import OptionView, ProductView
from src.bot.agent.grounding import _MULTIPLES, _quantities, tokens, written_units

Unit = Literal["kg", "g", "l", "ml", "pc", "rs"]  # rs: money to spend

# unit -> (base unit it needs, base units per one of it)
_TO_BASE: dict[str, tuple[str, int]] = {
    "kg": ("gram", 1000),
    "g": ("gram", 1),
    "l": ("millilitre", 1000),
    "ml": ("millilitre", 1),
}


@dataclass(frozen=True)
class Amount:
    value: Decimal
    unit: Unit | None


@dataclass(frozen=True)
class Fit:
    option: OptionView
    base_quantity: int


@dataclass(frozen=True)
class FitChoice:
    """The amount does not fit: "unit" (wrong kind of unit) or "no_pack" (no whole packs)."""

    reason: str
    choices: tuple[Fit, ...]


def _whole(value: Decimal) -> int | None:
    return int(value) if value == value.to_integral_value() else None


def _fit_count(count: Decimal, option: OptionView) -> Fit | FitChoice:
    whole = _whole(count)
    if whole is None or whole <= 0:
        lower = int(count)
        packs = [n for n in (lower, lower + 1) if n > 0]
        size = option.base_units_per_input_unit
        return FitChoice("no_pack", tuple(Fit(option, n * size) for n in packs))
    return Fit(option, whole * option.base_units_per_input_unit)


def _fit_base(base: int, product: ProductView) -> Fit | FitChoice:
    measured = [o for o in product.options if o.kind == "measured"]
    if measured:
        return Fit(measured[0], base)
    packs = [o for o in product.options if o.kind == "fixed"]
    exact = [o for o in packs if o.base_units_per_input_unit == base]
    if exact:
        return Fit(exact[0], base)
    dividing = [o for o in packs if base % o.base_units_per_input_unit == 0]
    if dividing:
        return Fit(max(dividing, key=lambda o: o.base_units_per_input_unit), base)
    if not packs:
        return FitChoice("no_pack", ())
    smallest = min(packs, key=lambda o: o.base_units_per_input_unit)
    size = smallest.base_units_per_input_unit
    counts = [n for n in (base // size, base // size + 1) if n > 0]
    return FitChoice("no_pack", tuple(Fit(smallest, n * size) for n in counts))


def _fit_money(rupees: Decimal, product: ProductView, option: OptionView | None) -> Fit | FitChoice:
    """What the money buys at the shop's price: the weight or volume of a loose item, or
    whole packs. Money that does not buy whole packs offers the nearest pack counts."""
    paise = rupees * 100
    options = (option,) if option is not None else product.options
    measured = [o for o in options if o.kind == "measured" and o.price_paise > 0]
    if measured:
        o = measured[0]
        base = int(paise * o.priced_base_quantity / o.price_paise)  # never more than paid for
        return Fit(o, base) if base > 0 else FitChoice("no_pack", ())
    packs = [o for o in options if o.kind == "fixed" and o.price_paise > 0]
    exact = [o for o in packs if paise % o.price_paise == 0]
    if exact:
        o = max(exact, key=lambda x: x.base_units_per_input_unit)
        return Fit(o, int(paise // o.price_paise) * o.base_units_per_input_unit)
    if not packs:
        return FitChoice("no_pack", ())
    cheapest = min(packs, key=lambda o: o.price_paise)
    lower = int(paise // cheapest.price_paise)
    size = cheapest.base_units_per_input_unit
    return FitChoice("no_pack", tuple(Fit(cheapest, n * size) for n in (lower, lower + 1) if n > 0))


# A weight or volume this many times the biggest pack is not what the product is for:
# "1 kg" of a 22 g snack pack means the model picked the wrong product ("aloo" -> Aloo Sev).
_DOUBTFUL_PACKS = 5


def doubtful_pick(product: ProductView, amount: Amount) -> bool:
    """The amount suggests the customer meant some other product than this one.

    True when a weight or volume is asked of a product sold only by count, or one that
    needs more than _DOUBTFUL_PACKS of its biggest pack. A count ("4 Marie Gold") or
    money is never doubtful, and nor is a product sold loose."""
    if amount.unit not in _TO_BASE:
        return False
    needs, factor = _TO_BASE[amount.unit]
    if product.base_unit != needs:
        return True
    if any(o.kind == "measured" for o in product.options):
        return False
    biggest = max((o.base_units_per_input_unit for o in product.options), default=0)
    return biggest > 0 and amount.value * factor > biggest * _DOUBTFUL_PACKS


def fit_amount(
    product: ProductView, amount: Amount, option: OptionView | None = None
) -> Fit | FitChoice | None:
    """How the amount maps onto the product; ``None`` means "ask which size" first."""
    if amount.unit == "rs":
        return _fit_money(amount.value, product, option)
    if amount.unit in _TO_BASE:
        needs, factor = _TO_BASE[amount.unit]
        if product.base_unit != needs:
            return FitChoice("unit", ())
        base = amount.value * factor
        whole = _whole(base)
        if whole is None or whole <= 0:
            return FitChoice("no_pack", ())
        if option is not None:
            if option.kind == "measured" or whole % option.base_units_per_input_unit == 0:
                return Fit(option, whole)
            return _fit_base(whole, ProductView(product.id, product.name, product.in_stock,
                                                (option,), product.base_unit))  # fmt: skip
        return _fit_base(whole, product)
    if amount.unit == "pc" and product.base_unit != "piece":
        sold = (option,) if option is not None else product.options
        if not any(o.kind == "fixed" for o in sold):
            return FitChoice("unit", ())  # "2 packet" of a product sold only loose
    # a count of packs ("3", "3 packet")
    if option is not None:
        return _fit_count(amount.value, option)
    packs = [o for o in product.options if o.kind == "fixed"]
    if len(packs) == 1:
        return _fit_count(amount.value, packs[0])
    return None


def format_base(base_quantity: int, base_unit: str) -> str:
    """A plain amount in base units: "1.5 kg", "700 g", "3 pc"."""
    if base_unit == "gram":
        big, small = "kg", "g"
    elif base_unit == "millilitre":
        big, small = "l", "ml"
    else:
        return f"{base_quantity} pc"
    if base_quantity >= 1000:
        value = Decimal(base_quantity) / 1000
        return f"{value.normalize():f} {big}"
    return f"{base_quantity} {small}"


def describe(option: OptionView, base_unit: str, base_quantity: int) -> str:
    """How a cart amount reads: "2 × 1 kg" for packs, "1.5 kg" or "700 g" for loose."""
    if option.kind == "fixed":
        packs = base_quantity // option.base_units_per_input_unit
        return f"{packs} × {option.label}"
    return format_base(base_quantity, base_unit)


# "do" / "दो" after these is the verb "give / let" ("rehne do", "de do"), not the number two
_BEFORE_VERB_DO = {
    "de", "bhej", "kar", "le", "rehne", "rahne", "chhod", "chod", "jaane", "jane", "mat",
    "bas", "daal", "dal", "nikal", "nikaal", "hata", "ghata", "badha", "rakh", "bata",
    "दे", "भेज", "कर", "ले", "रहने", "छोड़", "जाने", "मत", "बस", "डाल", "निकाल", "हटा",
}  # fmt: skip


def read_amount(text: str) -> Amount | None:
    """Read a typed answer to "Kitna?": exactly one amount and at most one unit."""
    words = tokens(text)
    words = [
        w
        for i, w in enumerate(words)
        if not (w in ("do", "दो") and i > 0 and words[i - 1] in _BEFORE_VERB_DO)
    ]
    found = _quantities(words)
    sizes = [_MULTIPLES[w] for w in words if w in _MULTIPLES]
    if sizes:  # grounding keeps "1" and "12"; an answer of "ek darjan" means 12
        bare = _quantities([w for w in words if w not in _MULTIPLES])
        found = {n * sizes[0] for n in bare} if bare else {Decimal(sizes[0])}
    units = written_units(words)
    if len(found) != 1 or len(units) > 1:
        return None
    unit = next(iter(units)) if units else None
    return Amount(next(iter(found)), unit)  # type: ignore[arg-type]
