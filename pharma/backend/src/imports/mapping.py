import unicodedata

from src.shared.errors import Unprocessable

TARGETS: tuple[str, ...] = (
    "brand_name",
    "generic_name",
    "strength",
    "dosage_form",
    "manufacturer",
    "pack_size",
    "unit",
    "barcode",
    "quantity",
    "batch_no",
    "expiry_date",
    "mrp",
    "sale_price",
    "ptr",
    "ptc",
    "purchase_cost",
)

REQUIRED_TARGETS: frozenset[str] = frozenset({"brand_name", "quantity"})

HEADER_ALIASES: dict[str, tuple[str, ...]] = {
    "brand_name": ("item name", "product", "product name", "medicine", "item", "name", "दवा"),
    "generic_name": ("generic", "salt", "composition"),
    "strength": ("strength",),
    "dosage_form": ("dosage form", "form"),
    "manufacturer": ("company", "mfr", "mfg", "manufacturer"),
    "pack_size": ("pack", "packing", "pack size"),
    "unit": ("unit",),
    "barcode": ("barcode",),
    "quantity": ("qty", "quantity", "stock", "closing stock", "cl stock", "balance", "मात्रा"),
    "batch_no": ("batch", "batch no"),
    "expiry_date": ("expiry", "exp", "exp date"),
    "mrp": ("mrp", "m r p"),
    "sale_price": ("rate", "sale rate", "selling price"),
    "ptr": ("ptr",),
    "ptc": ("ptc",),
    "purchase_cost": ("purchase rate", "p rate", "cost", "purchase price"),
}


def normalize_header(raw: str) -> str:
    chars: list[str] = []
    for ch in raw.strip().casefold():
        cat = unicodedata.category(ch)
        if cat.startswith(("P", "S")):
            chars.append(" ")
        else:
            chars.append(ch)
    return " ".join("".join(chars).split())


def _build_alias_lookup() -> dict[str, str]:
    lookup: dict[str, str] = {}
    for target in TARGETS:
        lookup[normalize_header(target)] = target
        for alias in HEADER_ALIASES.get(target, ()):
            lookup[normalize_header(alias)] = target
    return lookup


_ALIAS_LOOKUP: dict[str, str] = _build_alias_lookup()


def match_row_headers(row: list[str]) -> dict[str, int]:
    mapping: dict[str, int] = {}
    for idx, cell in enumerate(row):
        norm = normalize_header(cell)
        if not norm:
            continue
        target = _ALIAS_LOOKUP.get(norm)
        if target is None:
            # Also handle compacted acronyms like "m.r.p." -> "m r p" -> "mrp"
            compact = norm.replace(" ", "")
            target = _ALIAS_LOOKUP.get(compact)
        if target is not None and target not in mapping:
            mapping[target] = idx
    return mapping


def find_header(rows: list[list[str]]) -> tuple[int, dict[str, int]]:
    for idx, row in enumerate(rows[:10]):
        mapping = match_row_headers(row)
        if len(mapping) >= 2 and ("brand_name" in mapping or "quantity" in mapping):
            return idx, mapping
    raise Unprocessable(
        "header_not_found",
        "Could not detect header row in the first 10 rows",
    )
