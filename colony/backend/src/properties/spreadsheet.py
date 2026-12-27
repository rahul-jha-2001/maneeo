"""The flats import sheet: the template, and reading a filled one. No database here."""

import zipfile
from dataclasses import dataclass, field
from io import BytesIO

from openpyxl import Workbook, load_workbook

from src.identity.phone import normalize_in_phone
from src.properties.schemas import ImportProblem, ImportRow
from src.shared.errors import Unprocessable

HEADINGS = (
    "Block",
    "Flat",
    "Floor",
    "Area (sq ft)",
    "Owner name",
    "Owner phone",
    "Tenant name",
    "Tenant phone",
)
# Skipped on upload, so a template sent back untouched never invites a stranger.
EXAMPLE = ("A", "101", "1", "950", "Example Owner", "9876543210", "", "")
MAX_ROWS = 5_000
_MAX_UNZIPPED_BYTES = 50 * 1024 * 1024


@dataclass
class Sheet:
    rows: list[ImportRow] = field(default_factory=list)
    problems: list[ImportProblem] = field(default_factory=list)


def safe_cell(value: str) -> str:
    return f"'{value}" if value.startswith(("=", "+", "-", "@")) else value


def build_template() -> bytes:
    workbook = Workbook()
    sheet = workbook.worksheets[0]
    sheet.title = "Flats"
    sheet.append(HEADINGS)
    sheet.append([safe_cell(value) for value in EXAMPLE])
    for column in "ABCDEFGH":
        sheet.column_dimensions[column].width = 16
    buffer = BytesIO()
    workbook.save(buffer)
    return buffer.getvalue()


def _text(value: object) -> str:
    if value is None:
        return ""
    if isinstance(value, float) and value.is_integer():
        value = int(value)
    return " ".join(str(value).split())


def _cells(content: bytes) -> list[tuple[int, list[str]]]:
    """Headings row, then every row that is not blank, with its number in the sheet."""
    with zipfile.ZipFile(BytesIO(content)) as archive:
        if sum(item.file_size for item in archive.infolist()) > _MAX_UNZIPPED_BYTES:
            raise ValueError("unzips too large")
    workbook = load_workbook(BytesIO(content), read_only=True, data_only=True)
    try:
        sheet = workbook.worksheets[0]
        sheet.reset_dimensions()  # some programs write the sheet size wrong
        found: list[tuple[int, list[str]]] = []
        values = sheet.iter_rows(max_col=len(HEADINGS), values_only=True)
        for number, row in enumerate(values, start=1):
            cells = [_text(value) for value in row]
            cells += [""] * (len(HEADINGS) - len(cells))
            if number == 1 or any(cells):
                found.append((number, cells))
            if len(found) > MAX_ROWS + 1:
                break
        return found
    finally:
        workbook.close()


def _whole_number(text: str, low: int, high: int) -> int | None:
    try:
        value = float(text.replace(",", ""))
    except ValueError:
        return None
    return int(value) if value.is_integer() and low <= value <= high else None


def _read_row(number: int, cells: list[str], sheet: Sheet) -> None:
    found: list[ImportProblem] = []

    def problem(column: int, message: str) -> None:
        found.append(ImportProblem(row=number, column=HEADINGS[column], message=message))

    block, flat, floor_text, area_text = cells[:4]
    for column, value, limit in ((0, block, 40), (1, flat, 20)):
        if not value and column == 1:  # whether a block is needed depends on the other rows
            problem(column, f"{HEADINGS[column]} is missing")
        elif len(value) > limit:
            problem(column, f"{HEADINGS[column]} is too long")
    floor = _whole_number(floor_text, -5, 200) if floor_text else None
    if floor_text and floor is None:
        problem(2, "Floor must be a whole number from -5 to 200")
    area = _whole_number(area_text, 1, 100_000) if area_text else None
    if area_text and area is None:
        problem(3, "Area must be a whole number above 0")

    people: list[tuple[str | None, str | None]] = []
    for column in (4, 6):
        name, phone = cells[column], cells[column + 1]
        if len(name) > 120:
            problem(column, "Name is too long")
        if name and not phone:
            problem(column + 1, "Phone number is missing")
        if phone and not name:
            problem(column, "Name is missing")
        if phone:
            try:
                phone = normalize_in_phone(phone)
            except Unprocessable:
                problem(column + 1, "Phone number is not a 10-digit Indian number")
        people.append((name or None, phone or None))
    (owner_name, owner_phone), (tenant_name, tenant_phone) = people
    if owner_phone and owner_phone == tenant_phone:
        problem(7, "Owner and tenant have the same phone number")

    if found:
        sheet.problems += found
        return
    sheet.rows.append(
        ImportRow(
            row=number,
            block=block,
            flat=flat,
            floor=floor,
            area_sqft=area,
            owner_name=owner_name,
            owner_phone=owner_phone,
            tenant_name=tenant_name,
            tenant_phone=tenant_phone,
        )
    )


def _file_problem(message: str) -> Sheet:
    return Sheet(problems=[ImportProblem(row=1, column=None, message=message)])


def read_sheet(content: bytes) -> Sheet:
    try:
        cells = _cells(content)
    except Exception:  # openpyxl raises many unrelated types for a damaged file
        return _file_problem("This is not an Excel (.xlsx) file")
    headings = [value.casefold() for value in cells[0][1]] if cells else []
    if headings != [heading.casefold() for heading in HEADINGS]:
        return _file_problem("The headings in the first row are wrong. Use the template")
    if len(cells) > MAX_ROWS + 1:
        return _file_problem("The sheet has more than 5,000 rows. Split it into smaller files")

    sheet = Sheet()
    seen: dict[tuple[str, str], int] = {}
    for number, row in cells[1:]:
        if tuple(row) == EXAMPLE:
            continue
        key = (row[0].casefold(), row[1].casefold())
        if all(key) and key in seen:
            sheet.problems.append(
                ImportProblem(row=number, column="Flat", message=f"Same flat as row {seen[key]}")
            )
            continue
        seen[key] = number
        _read_row(number, row, sheet)
    return sheet
