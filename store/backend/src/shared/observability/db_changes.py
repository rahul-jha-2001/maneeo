import json
import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Any

from sqlalchemy import event, inspect
from sqlalchemy.orm import Session

from src.shared.observability.logging import get_logger
from src.shared.observability.redaction import redact
from src.shared.observability.tracing import add_span_event

MASKED_COLUMNS: frozenset[str] = frozenset(
    {
        "phone_number",
        "customer_phone",
        "firebase_uid",
        "join_code",
        "upi_vpa",
        "upi_payee_name",
        "upi_reference",
    }
)
OMITTED_COLUMNS: frozenset[str] = frozenset({"content", "thumbnail", "embedding"})
BOT_OMITTED_COLUMNS = {
    "bot_conversations": frozenset({"seed_cart"}),
    "bot_chat_messages": frozenset({"body", "payload", "parse", "whatsapp_message_id"}),
    # The order as the bot sees it: customer name, phone and delivery address.
    "bot_outbox": frozenset({"payload"}),
}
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


def _pk_from_state(state: Any) -> str:
    """Primary key read from the instance dict (never triggers a load)."""
    mapper = state.mapper
    return _pk(
        [state.dict.get(mapper.get_property_by_column(col).key) for col in mapper.primary_key]
    )


def collect_changes(session: Session, room: int = MAX_CHANGES) -> tuple[list[dict[str, Any]], int]:
    """Describe the pending (flushed) changes of ``session``.

    Returns ``(changes, total)``: at most ``room`` detailed changes, plus the true total,
    so a bulk flush does not build thousands of dicts it will immediately discard.
    """
    changes: list[dict[str, Any]] = []
    total = 0

    for obj in session.new:
        total += 1
        if len(changes) >= room:
            continue
        state = inspect(obj)
        columns = {}
        omitted = OMITTED_COLUMNS | BOT_OMITTED_COLUMNS.get(
            state.mapper.local_table.name, frozenset()
        )
        for attr in state.mapper.column_attrs:
            if attr.key in omitted:
                continue
            value = state.dict.get(attr.key)
            if value is not None:
                columns[attr.key] = MASK if attr.key in MASKED_COLUMNS else [None, _jsonable(value)]
        changes.append(
            {
                "table": state.mapper.local_table.name,
                "op": "insert",
                "pk": _pk_from_state(state),
                "columns": columns,
            }
        )

    for obj in session.dirty:
        if len(changes) >= room:
            total += 1 if session.is_modified(obj) else 0
            continue
        state = inspect(obj)
        columns = {}
        omitted = OMITTED_COLUMNS | BOT_OMITTED_COLUMNS.get(
            state.mapper.local_table.name, frozenset()
        )
        for attr in state.mapper.column_attrs:
            if attr.key in omitted:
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
            total += 1
            changes.append(
                {
                    "table": state.mapper.local_table.name,
                    "op": "update",
                    "pk": _pk(state.identity),
                    "columns": columns,
                }
            )

    for obj in session.deleted:
        total += 1
        if len(changes) >= room:
            continue
        state = inspect(obj)
        changes.append(
            {
                "table": state.mapper.local_table.name,
                "op": "delete",
                "pk": _pk(state.identity),
                "columns": {},
            }
        )
    return changes, total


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
    accumulated = session.info.setdefault(_INFO_KEY, {"changes": [], "total": 0})
    changes, total = collect_changes(session, MAX_CHANGES - len(accumulated["changes"]))
    if not total:
        return
    accumulated["total"] += total
    accumulated["changes"].extend(changes)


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
            "changes": json.dumps(redact(payload["changes"]))[:_MAX_SPAN_EVENT_CHARS],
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
