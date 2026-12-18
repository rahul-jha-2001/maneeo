import calendar
import re
from dataclasses import dataclass
from datetime import date, datetime
from decimal import Decimal, InvalidOperation
from typing import Any

from src.imports.mapping import REQUIRED_TARGETS
from src.shared.errors import Unprocessable
from src.shared.money import parse_rupees_to_paise
from src.stock.medicines import medicine_key

_MM_YY_RE = re.compile(r"^(\d{1,2})[/\-](\d{2})$")
_MM_YYYY_RE = re.compile(r"^(\d{1,2})[/\-](\d{4})$")
_MMM_YY_RE = re.compile(r"^([A-Za-z]{3})[\s/\-]+(\d{2,4})$")
_ISO_DATE_RE = re.compile(r"^(\d{4})-(\d{2})-(\d{2})$")
_DD_MM_YYYY_RE = re.compile(r"^(\d{1,2})[/\-](\d{1,2})[/\-](\d{4})$")

_MONTH_ABBR = {
    "jan": 1,
    "feb": 2,
    "mar": 3,
    "apr": 4,
    "may": 5,
    "jun": 6,
    "jul": 7,
    "aug": 8,
    "sep": 9,
    "oct": 10,
    "nov": 11,
    "dec": 12,
}


@dataclass(frozen=True)
class RowError:
    row: int
    column: str
    message: str

    def to_dict(self) -> dict[str, Any]:
        return {"row": self.row, "column": self.column, "message": self.message}


@dataclass(frozen=True)
class ImportItem:
    brand_name: str
    generic_name: str | None
    strength: str | None
    dosage_form: str | None
    manufacturer: str | None
    pack_size: str | None
    unit: str | None
    barcode: str | None
    quantity: int
    batch_no: str | None
    expiry_date: date | None
    mrp_paise: int | None
    sale_price_paise: int | None
    ptr_paise: int | None
    ptc_paise: int | None
    purchase_cost_paise: int | None
    name_key: str

    def to_dict(self) -> dict[str, Any]:
        return {
            "brand_name": self.brand_name,
            "generic_name": self.generic_name,
            "strength": self.strength,
            "dosage_form": self.dosage_form,
            "manufacturer": self.manufacturer,
            "pack_size": self.pack_size,
            "unit": self.unit,
            "barcode": self.barcode,
            "quantity": self.quantity,
            "batch_no": self.batch_no,
            "expiry_date": self.expiry_date.isoformat() if self.expiry_date else None,
            "mrp_paise": self.mrp_paise,
            "sale_price_paise": self.sale_price_paise,
            "ptr_paise": self.ptr_paise,
            "ptc_paise": self.ptc_paise,
            "purchase_cost_paise": self.purchase_cost_paise,
            "name_key": self.name_key,
        }

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "ImportItem":
        exp_raw = data.get("expiry_date")
        exp = date.fromisoformat(exp_raw) if isinstance(exp_raw, str) and exp_raw else None
        return cls(
            brand_name=str(data["brand_name"]),
            generic_name=data.get("generic_name"),
            strength=data.get("strength"),
            dosage_form=data.get("dosage_form"),
            manufacturer=data.get("manufacturer"),
            pack_size=data.get("pack_size"),
            unit=data.get("unit"),
            barcode=data.get("barcode"),
            quantity=int(data["quantity"]),
            batch_no=data.get("batch_no"),
            expiry_date=exp,
            mrp_paise=data.get("mrp_paise"),
            sale_price_paise=data.get("sale_price_paise"),
            ptr_paise=data.get("ptr_paise"),
            ptc_paise=data.get("ptc_paise"),
            purchase_cost_paise=data.get("purchase_cost_paise"),
            name_key=str(data["name_key"]),
        )


@dataclass(frozen=True)
class ValidationResult:
    items: list[ImportItem]
    errors: list[RowError]
    data_row_count: int = 0


def parse_expiry(raw: str) -> date:
    text = raw.strip()
    if not text:
        raise ValueError("Empty expiry date")

    if m := _ISO_DATE_RE.fullmatch(text):
        return date(int(m.group(1)), int(m.group(2)), int(m.group(3)))

    if m := _DD_MM_YYYY_RE.fullmatch(text):
        return date(int(m.group(3)), int(m.group(2)), int(m.group(1)))

    if m := _MM_YY_RE.fullmatch(text):
        month = int(m.group(1))
        year = 2000 + int(m.group(2))
        if not 1 <= month <= 12:
            raise ValueError(f"Invalid month in expiry: {raw!r}")
        last_day = calendar.monthrange(year, month)[1]
        return date(year, month, last_day)

    if m := _MM_YYYY_RE.fullmatch(text):
        month = int(m.group(1))
        year = int(m.group(2))
        if not 1 <= month <= 12:
            raise ValueError(f"Invalid month in expiry: {raw!r}")
        last_day = calendar.monthrange(year, month)[1]
        return date(year, month, last_day)

    if m := _MMM_YY_RE.fullmatch(text):
        month_opt = _MONTH_ABBR.get(m.group(1).lower())
        if month_opt is None:
            raise ValueError(f"Invalid month in expiry: {raw!r}")
        yr_str = m.group(2)
        year = 2000 + int(yr_str) if len(yr_str) == 2 else int(yr_str)
        last_day = calendar.monthrange(year, month_opt)[1]
        return date(year, month_opt, last_day)

    # Try full ISO datetime string if Excel serialized one
    try:
        return datetime.fromisoformat(text).date()
    except ValueError:
        pass

    raise ValueError(f"Unsupported expiry date format: {raw!r}")


def _parse_quantity(raw: str) -> int:
    text = raw.strip().replace(",", "")
    if not text:
        raise ValueError("Quantity is required")
    try:
        dec = Decimal(text)
    except InvalidOperation as exc:
        raise ValueError(f"Invalid quantity: {raw!r}") from exc
    if not dec.is_finite() or dec < 0 or dec != dec.to_integral_value():
        raise ValueError(f"Quantity must be a non-negative integer: {raw!r}")
    return int(dec)


def _cell(row: list[str], mapping: dict[str, int], target: str) -> str:
    idx = mapping.get(target)
    if idx is None or idx >= len(row):
        return ""
    return row[idx].strip()


def _opt(value: str) -> str | None:
    stripped = value.strip()
    return stripped or None


def validate_rows(
    rows: list[list[str]],
    header_idx: int,
    mapping: dict[str, int],
) -> ValidationResult:
    missing = REQUIRED_TARGETS - set(mapping.keys())
    if missing:
        raise Unprocessable(
            "missing_required_columns",
            f"Missing required columns: {', '.join(sorted(missing))}",
        )

    errors: list[RowError] = []
    buckets: dict[str, tuple[ImportItem, int]] = {}
    data_row_count = 0

    for row_idx in range(header_idx + 1, len(rows)):
        row = rows[row_idx]
        if not any(cell.strip() for cell in row):
            continue

        brand_raw = _cell(row, mapping, "brand_name")
        first_cell = row[0].strip() if row else ""
        if brand_raw.casefold().startswith("total") or first_cell.casefold().startswith("total"):
            continue

        data_row_count += 1
        file_row = row_idx + 1
        row_has_error = False

        if not brand_raw:
            errors.append(RowError(file_row, "brand_name", "Brand name is required"))
            row_has_error = True

        qty_raw = _cell(row, mapping, "quantity")
        qty: int = 0
        try:
            qty = _parse_quantity(qty_raw)
        except ValueError as err:
            errors.append(RowError(file_row, "quantity", str(err)))
            row_has_error = True

        expiry_val: date | None = None
        exp_raw = _cell(row, mapping, "expiry_date")
        if exp_raw:
            try:
                expiry_val = parse_expiry(exp_raw)
            except ValueError as err:
                errors.append(RowError(file_row, "expiry_date", str(err)))
                row_has_error = True

        price_targets = ("mrp", "sale_price", "ptr", "ptc", "purchase_cost")
        parsed_prices: dict[str, int | None] = {}
        for target in price_targets:
            raw_price = _cell(row, mapping, target)
            if raw_price:
                try:
                    parsed_prices[target] = parse_rupees_to_paise(raw_price)
                except ValueError as err:
                    errors.append(RowError(file_row, target, str(err)))
                    row_has_error = True
                    parsed_prices[target] = None
            else:
                parsed_prices[target] = None

        if row_has_error:
            continue

        strength = _opt(_cell(row, mapping, "strength"))
        dosage_form = _opt(_cell(row, mapping, "dosage_form"))
        pack_size = _opt(_cell(row, mapping, "pack_size"))
        key = medicine_key(brand_raw, strength, dosage_form, pack_size)

        item = ImportItem(
            brand_name=brand_raw,
            generic_name=_opt(_cell(row, mapping, "generic_name")),
            strength=strength,
            dosage_form=dosage_form,
            manufacturer=_opt(_cell(row, mapping, "manufacturer")),
            pack_size=pack_size,
            unit=_opt(_cell(row, mapping, "unit")),
            barcode=_opt(_cell(row, mapping, "barcode")),
            quantity=qty,
            batch_no=_opt(_cell(row, mapping, "batch_no")),
            expiry_date=expiry_val,
            mrp_paise=parsed_prices["mrp"],
            sale_price_paise=parsed_prices["sale_price"],
            ptr_paise=parsed_prices["ptr"],
            ptc_paise=parsed_prices["ptc"],
            purchase_cost_paise=parsed_prices["purchase_cost"],
            name_key=key,
        )

        if key not in buckets:
            buckets[key] = (item, 1)
        else:
            prev, count = buckets[key]
            merged = ImportItem(
                brand_name=prev.brand_name,
                generic_name=item.generic_name or prev.generic_name,
                strength=prev.strength,
                dosage_form=prev.dosage_form,
                manufacturer=item.manufacturer or prev.manufacturer,
                pack_size=prev.pack_size,
                unit=item.unit or prev.unit,
                barcode=item.barcode or prev.barcode,
                quantity=prev.quantity + item.quantity,
                batch_no=None,
                expiry_date=None,
                mrp_paise=item.mrp_paise if item.mrp_paise is not None else prev.mrp_paise,
                sale_price_paise=(
                    item.sale_price_paise
                    if item.sale_price_paise is not None
                    else prev.sale_price_paise
                ),
                ptr_paise=item.ptr_paise if item.ptr_paise is not None else prev.ptr_paise,
                ptc_paise=item.ptc_paise if item.ptc_paise is not None else prev.ptc_paise,
                purchase_cost_paise=(
                    item.purchase_cost_paise
                    if item.purchase_cost_paise is not None
                    else prev.purchase_cost_paise
                ),
                name_key=key,
            )
            buckets[key] = (merged, count + 1)

    items = [entry[0] for entry in buckets.values()]
    return ValidationResult(items=items, errors=errors, data_row_count=data_row_count)
