"""Lists in time order, page by page, without losing rows that share a time."""

from dataclasses import dataclass
from datetime import datetime
from uuid import UUID

from fastapi import Depends, Query
from sqlalchemy import ColumnElement, tuple_
from sqlalchemy.orm import InstrumentedAttribute

from src.shared.errors import Unprocessable


@dataclass(frozen=True)
class Cursor:
    """The last row of the page before."""

    at: datetime
    id: UUID

    def __str__(self) -> str:
        return f"{self.at.isoformat()}_{self.id}"

    def older(
        self, at: InstrumentedAttribute[datetime], row_id: InstrumentedAttribute[UUID]
    ) -> ColumnElement[bool]:
        return tuple_(at, row_id) < (self.at, self.id)

    def newer(
        self, at: InstrumentedAttribute[datetime], row_id: InstrumentedAttribute[UUID]
    ) -> ColumnElement[bool]:
        return tuple_(at, row_id) > (self.at, self.id)


def _read_cursor(before: str | None = Query(default=None, max_length=100)) -> Cursor | None:
    if before is None:
        return None
    try:
        at, row_id = before.split("_")
        cursor = Cursor(datetime.fromisoformat(at), UUID(row_id))
    except ValueError:
        cursor = None
    if cursor is None or cursor.at.tzinfo is None:
        raise Unprocessable("bad_page", "Send next_before from the last page, unchanged")
    return cursor


PageStart = Depends(_read_cursor)
