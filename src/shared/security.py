import re

from src.shared.errors import ValidationException


def normalize_phone_number(phone: str) -> str:
    cleaned = re.sub(r"[\s\-\(\)]", "", phone.strip())
    if not cleaned:
        raise ValidationException("Phone number cannot be blank")
    if not cleaned.startswith("+"):
        if len(cleaned) == 10 and cleaned.isdigit():
            cleaned = "+91" + cleaned
        else:
            raise ValidationException(
                "Phone number must include country code in E.164 format (e.g. +91...)"
            )
    if not re.match(r"^\+[1-9]\d{7,14}$", cleaned):
        raise ValidationException("Invalid phone number format. Must be valid E.164 format")
    return cleaned
