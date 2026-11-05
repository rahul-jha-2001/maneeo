"""Phone normalisation: the same rule as the backend's normalize_phone_number."""

import re


class InvalidPhone(ValueError):
    pass


def normalize(phone: str) -> str:
    cleaned = re.sub(r"[\s\-\(\)]", "", phone.strip())
    if not cleaned:
        raise InvalidPhone("Phone number cannot be blank")
    if not cleaned.startswith("+"):
        if len(cleaned) == 10 and cleaned.isdigit():
            cleaned = "+91" + cleaned
        else:
            raise InvalidPhone(
                "Phone number must include country code in E.164 format (e.g. +91...)"
            )
    if not re.match(r"^\+[1-9]\d{7,14}$", cleaned):
        raise InvalidPhone("Invalid phone number format. Must be valid E.164 format")
    return cleaned
