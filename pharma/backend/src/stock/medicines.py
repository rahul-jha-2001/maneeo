from datetime import date, datetime
from zoneinfo import ZoneInfo

IST = ZoneInfo("Asia/Kolkata")


def _norm_part(value: str | None) -> str:
    if not value:
        return ""
    return " ".join(value.strip().casefold().split())


def medicine_key(
    brand_name: str,
    strength: str | None = None,
    dosage_form: str | None = None,
    pack_size: str | None = None,
) -> str:
    return "|".join(
        [
            _norm_part(brand_name),
            _norm_part(strength),
            _norm_part(dosage_form),
            _norm_part(pack_size),
        ]
    )


def today_ist() -> date:
    return datetime.now(IST).date()
