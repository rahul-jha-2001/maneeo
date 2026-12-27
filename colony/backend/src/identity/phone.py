import re

from src.shared.errors import Unprocessable

_STRIP_RE = re.compile(r"[\s\-().]+")


def normalize_in_phone(raw: str) -> str:
    """Normalize an Indian phone number to +91XXXXXXXXXX or raise Unprocessable."""
    cleaned = _STRIP_RE.sub("", raw.strip())
    if cleaned.startswith("+91"):
        digits = cleaned[3:]
    elif cleaned.startswith("+"):
        raise Unprocessable("invalid_phone", "Only Indian (+91) phone numbers are supported")
    elif len(cleaned) == 12 and cleaned.startswith("91"):
        digits = cleaned[2:]
    elif len(cleaned) == 11 and cleaned.startswith("0"):
        digits = cleaned[1:]
    else:
        digits = cleaned

    if len(digits) != 10 or not digits.isascii() or not digits.isdigit():
        raise Unprocessable("invalid_phone", "Phone number must be a valid 10-digit Indian number")

    return f"+91{digits}"
