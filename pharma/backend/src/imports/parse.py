import csv
import io
from datetime import date, datetime
from typing import Any

from openpyxl import load_workbook

from src.shared.errors import Unprocessable

XLSX_CONTENT_TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


def _cell_to_str(val: Any) -> str:
    if val is None:
        return ""
    if isinstance(val, datetime):
        return val.date().isoformat()
    if isinstance(val, date):
        return val.isoformat()
    if isinstance(val, bool):
        return str(val)
    if isinstance(val, float):
        if val.is_integer():
            return str(int(val))
        return str(val).strip()
    return str(val).strip()


def read_table(data: bytes, content_type: str) -> list[list[str]]:
    if content_type == XLSX_CONTENT_TYPE:
        try:
            wb = load_workbook(io.BytesIO(data), read_only=True, data_only=True)
        except Exception:
            raise Unprocessable("invalid_spreadsheet", "Could not read XLSX file") from None
        try:
            if not wb.worksheets:
                return []
            ws = wb.worksheets[0]
            rows: list[list[str]] = []
            for row in ws.iter_rows(values_only=True):
                rows.append([_cell_to_str(cell) for cell in row])
            return rows
        finally:
            wb.close()

    try:
        text_data = data.decode("utf-8-sig")
    except UnicodeDecodeError:
        raise Unprocessable("invalid_spreadsheet", "CSV must be UTF-8 encoded") from None

    reader = csv.reader(io.StringIO(text_data))
    return [[cell.strip() for cell in row] for row in reader]
