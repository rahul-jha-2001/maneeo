import logging
import sys
from collections.abc import Callable, MutableMapping
from typing import Any, Literal

import structlog
from opentelemetry import trace

from src.shared.config import get_settings
from src.shared.observability.redaction import redaction_processor

SERVICE_NAME = "maneeo-backend"
SERVICE_VERSION = "0.1.0"

EventDict = MutableMapping[str, Any]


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


def _add_trace_ids(logger: Any, method_name: str, event_dict: EventDict) -> EventDict:
    context = trace.get_current_span().get_span_context()
    if context.is_valid:
        event_dict["trace_id"] = format(context.trace_id, "032x")
        event_dict["span_id"] = format(context.span_id, "016x")
    return event_dict


def _sink_processor(sink: Callable[[dict[str, Any]], None]) -> structlog.typing.Processor:
    def process(logger: Any, method_name: str, event_dict: EventDict) -> str:
        sink(dict(event_dict))
        return ""

    return process


class _SilentHandler(logging.Handler):
    """Runs the formatter chain (which feeds the test sink) without writing output."""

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
        _add_trace_ids,
        structlog.processors.format_exc_info,
        redaction_processor,
    ]
    renderer: structlog.typing.Processor
    if sink is not None:
        renderer = _sink_processor(sink)
    elif log_format == "json":
        renderer = structlog.processors.JSONRenderer()
    else:
        renderer = structlog.dev.ConsoleRenderer()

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
            processors=[structlog.stdlib.ProcessorFormatter.remove_processors_meta, renderer],
        )
    )
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(level.upper())

    # uvicorn installs its own handlers; fold them into the chain. Its access log is
    # replaced by the request.completed event.
    for name in ("uvicorn", "uvicorn.error"):
        uvicorn_logger = logging.getLogger(name)
        uvicorn_logger.handlers = []
        uvicorn_logger.propagate = True
    access = logging.getLogger("uvicorn.access")
    access.handlers = []
    access.propagate = False
