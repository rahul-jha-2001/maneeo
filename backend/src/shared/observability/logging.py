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


def _add_cloud_logging_fields(logger: Any, method_name: str, event_dict: EventDict) -> EventDict:
    """Add the fields Google Cloud Logging reads from a JSON log line.

    `severity` gives the entry its level, `message` its summary line, and the trace
    fields link it to its trace in Cloud Trace. The original fields stay, so local
    tooling and existing queries keep working.
    https://cloud.google.com/logging/docs/structured-logging#special-payload-fields
    """
    event_dict["severity"] = str(event_dict.get("level", "info")).upper()
    event_dict["message"] = event_dict.get("event", "")
    project_id = get_settings().FIREBASE_PROJECT_ID
    trace_id = event_dict.get("trace_id")
    if project_id and trace_id:
        event_dict["logging.googleapis.com/trace"] = f"projects/{project_id}/traces/{trace_id}"
        event_dict["logging.googleapis.com/spanId"] = event_dict["span_id"]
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

    # uvicorn installs its own handlers; fold them into the chain. Its access log is
    # replaced by the request.completed event.
    for name in ("uvicorn", "uvicorn.error"):
        uvicorn_logger = logging.getLogger(name)
        uvicorn_logger.handlers = []
        uvicorn_logger.propagate = True
    access = logging.getLogger("uvicorn.access")
    access.handlers = []
    access.propagate = False
