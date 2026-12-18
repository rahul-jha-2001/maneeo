import re
from decimal import ROUND_HALF_UP, Decimal, InvalidOperation

_CURRENCY_PREFIX_RE = re.compile(r"^(?:₹|rs\.?)\s*", re.IGNORECASE)


def parse_rupees_to_paise(raw: str) -> int:
    """Parse a rupee string (e.g. '₹1,250.00', 'Rs. 12.5') into integer paise."""
    text = raw.strip()
    if not text:
        raise ValueError("Empty price value")
    text = _CURRENCY_PREFIX_RE.sub("", text)
    text = text.replace(",", "").replace(" ", "")
    if not text:
        raise ValueError("Empty price value")
    try:
        dec = Decimal(text)
    except InvalidOperation as exc:
        raise ValueError(f"Invalid rupee amount: {raw!r}") from exc
    if not dec.is_finite() or dec < 0:
        raise ValueError(f"Rupee amount must be non-negative: {raw!r}")
    paise = (dec * Decimal(100)).quantize(Decimal("1"), rounding=ROUND_HALF_UP)
    return int(paise)
