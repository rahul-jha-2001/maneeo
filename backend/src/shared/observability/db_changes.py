import json
import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import event, inspect
from sqlalchemy.orm import Session

from src.shared.observability.logging import get_logger
from src.shared.observability.tracing import add_span_event

MASKED_COLUMNS: frozenset[str] = frozenset(
    {
        "phone_number",
        "firebase_uid",
        "join_code",
        "upi_vpa",
        "upi_payee_name",
        "upi_reference",
    }
)
OMITTED_COLUMNS: frozenset[str] = frozenset({"content", "thumbnail", "embedding"})
MASK = "***"
MAX_CHANGES = 200
_MAX_VALUE_CHARS = 500
_MAX_SPAN_EVENT_CHARS = 8000
_INFO_KEY = "observability_changes"

logger = get_logger(__name__)
_installed = False


def _jsonable(value: Any) -> Any:
    if value is None or isinstance(value, bool | int | float):
        return value
    if isinstance(value, uuid.UUID | datetime | date | Decimal):
        return str(value)
    if isinstance(value, bytes | bytearray):
        return f"<{len(value)} bytes>"
    return str(value)[:_MAX_VALUE_CHARS]


def _pk(identity: Any) -> str:
    return ",".join(str(part) for part in identity) if identity else ""


def collect_changes(session: Session) -> list[dict[str, Any]]:
    """Describe the pending (flushed) inserts, updates and deletes of ``session``."""
    changes: list[dict[str, Any]] = []

    for obj in session.new:
        state = inspect(obj)
        columns = {}
        for attr in state.mapper.column_attrs:
            if attr.key in OMITTED_COLUMNS:
                continue
            value = state.dict.get(attr.key)
            if value is not None:
                columns[attr.key] = MASK if attr.key in MASKED_COLUMNS else [None, _jsonable(value)]
        changes.append(
            {
                "table": state.mapper.local_table.name,
                "op": "insert",
                "pk": _pk(state.mapper.primary_key_from_instance(obj)),
                "columns": columns,
            }
        )

    for obj in session.dirty:
        state = inspect(obj)
        columns = {}
        for attr in state.mapper.column_attrs:
            if attr.key in OMITTED_COLUMNS:
                continue
            history = state.attrs[attr.key].history
            if not history.has_changes():
                continue
            if attr.key in MASKED_COLUMNS:
                columns[attr.key] = MASK
                continue
            old = history.deleted[0] if history.deleted else None
            new = history.added[0] if history.added else None
            columns[attr.key] = [_jsonable(old), _jsonable(new)]
        if columns:
            changes.append(
                {
                    "table": state.mapper.local_table.name,
                    "op": "update",
                    "pk": _pk(state.identity),
                    "columns": columns,
                }
            )

    for obj in session.deleted:
        state = inspect(obj)
        changes.append(
            {
                "table": state.mapper.local_table.name,
                "op": "delete",
                "pk": _pk(state.identity),
                "columns": {},
            }
        )
    return changes


def _swallow(fn: Any) -> Any:
    """Recorder failures must never fail the request."""

    def wrapper(*args: Any, **kwargs: Any) -> None:
        try:
            fn(*args, **kwargs)
        except Exception as exc:
            try:
                logger.warning("observability.db_changes.error", error=repr(exc))
            except Exception:  # noqa: S110
                pass

    return wrapper


@_swallow
def _after_flush(session: Session, flush_context: Any) -> None:
    changes = collect_changes(session)
    if not changes:
        return
    accumulated = session.info.setdefault(_INFO_KEY, {"changes": [], "total": 0})
    accumulated["total"] += len(changes)
    room = MAX_CHANGES - len(accumulated["changes"])
    accumulated["changes"].extend(changes[: max(room, 0)])


def _emit(session: Session, kind: str) -> None:
    accumulated = session.info.pop(_INFO_KEY, None)
    if not accumulated or not accumulated["total"]:
        return
    payload = {
        "changes": accumulated["changes"],
        "count": accumulated["total"],
        "truncated": accumulated["total"] > len(accumulated["changes"]),
    }
    logger.info(f"db.changes.{kind}", **payload)
    add_span_event(
        f"db.changes.{kind}",
        {
            "count": payload["count"],
            "truncated": payload["truncated"],
            "changes": json.dumps(payload["changes"])[:_MAX_SPAN_EVENT_CHARS],
        },
    )


@_swallow
def _after_commit(session: Session) -> None:
    _emit(session, "committed")


@_swallow
def _after_rollback(session: Session) -> None:
    _emit(session, "rolled_back")


def install_change_recorder() -> None:
    """Attach the listeners to every ORM session (idempotent)."""
    global _installed
    if _installed:
        return
    event.listen(Session, "after_flush", _after_flush)
    event.listen(Session, "after_commit", _after_commit)
    event.listen(Session, "after_rollback", _after_rollback)
    _installed = True
