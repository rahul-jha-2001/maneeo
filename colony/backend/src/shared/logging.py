import logging
import sys
from collections.abc import Callable, MutableMapping
from typing import Any, Literal

import structlog

from src.shared.config import get_settings

SERVICE_NAME = "maneeo-colony-backend"
SERVICE_VERSION = "0.1.0"

EventDict = MutableMapping[str, Any]

MASK = "***"
SENSITIVE_KEYS: frozenset[str] = frozenset(
    {
        "authorization",
        "token",
        "id_token",
        "password",
        "phone_number",
        "phone",
        "visitor_phone",
        "pin",
        "code",
        "enrol_code",
        "fcm_token",
        "firebase_uid",
    }
)
_TAIL_KEYS: frozenset[str] = frozenset({"idempotency_key"})


def redact(value: Any) -> Any:
    """Return a deep copy of ``value`` with sensitive mapping keys masked."""
    if isinstance(value, dict):
        return {key: _redact_entry(key, item) for key, item in value.items()}
    if isinstance(value, list | tuple):
        return [redact(item) for item in value]
    return value


def _redact_entry(key: Any, item: Any) -> Any:
    lowered = key.lower() if isinstance(key, str) else key
    if lowered in SENSITIVE_KEYS:
        return MASK
    if lowered in _TAIL_KEYS:
        if isinstance(item, list | tuple):
            return [_tail(part) for part in item]
        return _tail(item)
    return redact(item)


def _tail(value: Any) -> Any:
    if isinstance(value, str) and value != MASK:
        return f"…{value[-6:]}"
    return value


def _redaction_processor(logger: Any, method_name: str, event_dict: EventDict) -> EventDict:
    return redact(dict(event_dict))  # type: ignore[no-any-return]


def bind_request_context(**kwargs: Any) -> None:
    structlog.contextvars.bind_contextvars(**kwargs)


def clear_request_context() -> None:
    structlog.contextvars.clear_contextvars()


def get_logger(name: str | None = None) -> structlog.stdlib.BoundLogger:
    logger: structlog.stdlib.BoundLogger = structlog.stdlib.get_logger(name)
    return logger


def _add_static_fields(logger: Any, method_name: str, event_dict: EventDict) -> EventDict:
    event_dict["service"] = SERVICE_NAME
    event_dict["version"] = SERVICE_VERSION
    event_dict["environment"] = get_settings().ENVIRONMENT
    return event_dict


def _add_cloud_logging_fields(logger: Any, method_name: str, event_dict: EventDict) -> EventDict:
    event_dict["severity"] = str(event_dict.get("level", "info")).upper()
    event_dict["message"] = event_dict.get("event", "")
    return event_dict


def _sink_processor(sink: Callable[[dict[str, Any]], None]) -> structlog.typing.Processor:
    def process(logger: Any, method_name: str, event_dict: EventDict) -> str:
        sink(dict(event_dict))
        return ""

    return process


class _SilentHandler(logging.Handler):
    def emit(self, record: logging.LogRecord) -> None:
        self.format(record)


def configure_logging(
    *,
    log_format: Literal["console", "json"],
    level: str,
    sink: Callable[[dict[str, Any]], None] | None = None,
) -> None:
    """Route structlog and stdlib logging through one processor chain. Idempotent."""
    shared: list[structlog.typing.Processor] = [
        structlog.contextvars.merge_contextvars,
        structlog.stdlib.add_log_level,
        structlog.processors.TimeStamper(fmt="iso", utc=True),
        _add_static_fields,
        structlog.processors.format_exc_info,
        _redaction_processor,
    ]
    renderers: list[structlog.typing.Processor]
    if sink is not None:
        renderers = [_sink_processor(sink)]
    elif log_format == "json":
        renderers = [_add_cloud_logging_fields, structlog.processors.JSONRenderer()]
    else:
        renderers = [structlog.dev.ConsoleRenderer()]

    structlog.configure(
        processors=[*shared, structlog.stdlib.ProcessorFormatter.wrap_for_formatter],
        logger_factory=structlog.stdlib.LoggerFactory(),
        wrapper_class=structlog.stdlib.BoundLogger,
        cache_logger_on_first_use=False,
    )

    handler: logging.Handler = (
        _SilentHandler() if sink is not None else logging.StreamHandler(sys.stdout)
    )
    handler.setFormatter(
        structlog.stdlib.ProcessorFormatter(
            foreign_pre_chain=shared,
            processors=[structlog.stdlib.ProcessorFormatter.remove_processors_meta, *renderers],
        )
    )
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(level.upper())

    for name in ("uvicorn", "uvicorn.error"):
        uvicorn_logger = logging.getLogger(name)
        uvicorn_logger.handlers = []
        uvicorn_logger.propagate = True
    access = logging.getLogger("uvicorn.access")
    access.handlers = []
    access.propagate = False
