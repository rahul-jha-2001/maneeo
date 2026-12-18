from datetime import date
from pathlib import Path

import pytest

from src.imports.mapping import find_header
from src.imports.parse import read_table
from src.imports.validate import parse_expiry, validate_rows

FIXTURES = Path(__file__).parent / "fixtures"
XLSX_MIME = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def test_marg_like_header_found_on_row_3() -> None:
    rows = read_table((FIXTURES / "marg_like.xlsx").read_bytes(), XLSX_MIME)
    header_idx, mapping = find_header(rows)
    assert header_idx == 2  # 0-based index 2 == row 3
    assert "brand_name" in mapping
    assert "quantity" in mapping
    assert "mrp" in mapping
    assert "sale_price" in mapping


def test_total_row_skipped() -> None:
    rows = read_table((FIXTURES / "marg_like.xlsx").read_bytes(), XLSX_MIME)
    header_idx, mapping = find_header(rows)
    result = validate_rows(rows, header_idx, mapping)
    assert result.errors == []
    brands = [item.brand_name for item in result.items]
    assert all(not b.lower().startswith("total") for b in brands)
    assert len(result.items) == 2


def test_batches_aggregated_quantity_summed() -> None:
    rows = read_table((FIXTURES / "marg_like.xlsx").read_bytes(), XLSX_MIME)
    header_idx, mapping = find_header(rows)
    result = validate_rows(rows, header_idx, mapping)
    assert result.errors == []
    by_brand = {item.brand_name.lower(): item for item in result.items}
    dolo = by_brand["dolo 650"]
    assert dolo.quantity == 25
    assert dolo.batch_no is None
    assert dolo.expiry_date is None

    azithral = by_brand["azithral 500"]
    assert azithral.quantity == 8
    assert azithral.batch_no == "AZ99"
    assert azithral.expiry_date == date(2027, 3, 31)


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("03/27", date(2027, 3, 31)),
        ("Mar-27", date(2027, 3, 31)),
        ("2027-03-15", date(2027, 3, 15)),
        ("15/03/2027", date(2027, 3, 15)),
    ],
)
def test_parse_expiry(raw: str, expected: date) -> None:
    assert parse_expiry(raw) == expected


def test_hindi_headers_map() -> None:
    csv_bytes = "दवा,मात्रा,MRP\nडोलो 650,15,30.00\n".encode()
    rows = read_table(csv_bytes, "text/csv")
    header_idx, mapping = find_header(rows)
    assert header_idx == 0
    assert mapping["brand_name"] == 0
    assert mapping["quantity"] == 1
    assert mapping["mrp"] == 2
    result = validate_rows(rows, header_idx, mapping)
    assert result.errors == []
    assert len(result.items) == 1
    assert result.items[0].quantity == 15


def test_bad_quantity_row_error_reports_file_row_number() -> None:
    rows = read_table((FIXTURES / "errors.csv").read_bytes(), "text/csv")
    header_idx, mapping = find_header(rows)
    result = validate_rows(rows, header_idx, mapping)
    assert len(result.errors) == 1
    err = result.errors[0]
    assert err.row == 3
    assert err.column == "quantity"
