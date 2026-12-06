import functools
import inspect
import json
import re
from collections.abc import Awaitable, Callable
from typing import Any, ParamSpec, TypeVar, cast

from fastapi import FastAPI
from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter
from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor
from opentelemetry.instrumentation.requests import RequestsInstrumentor
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor, SimpleSpanProcessor, SpanExporter
from opentelemetry.sdk.trace.sampling import ParentBased, TraceIdRatioBased
from opentelemetry.trace import Span, Status, StatusCode
from sqlalchemy import event
from sqlalchemy.engine import Engine

from src.shared.config import Settings
from src.shared.errors import AppException
from src.shared.observability.logging import SERVICE_NAME, SERVICE_VERSION
from src.shared.observability.redaction import MASK, SENSITIVE_KEYS, redact

P = ParamSpec("P")
R = TypeVar("R")

# Tracing owns its provider instead of the process-global one, so it can be
# reconfigured (tests) without OpenTelemetry's "provider already set" error.
_provider: TracerProvider | None = None
_instrumented_engine: Engine | None = None
_instrumented_app: FastAPI | None = None
_cached_tracer: trace.Tracer | None = None
_MAX_STATEMENT_CHARS = 2000
_MAX_DETAILS_CHARS = 1000


def _before_cursor_execute(
    conn: Any, cursor: Any, statement: str, parameters: Any, context: Any, executemany: bool
) -> None:
    tracer = _tracer()
    if tracer is None:
        return
    verb = statement.lstrip().split(None, 1)[0].upper() if statement.strip() else "SQL"
    span = tracer.start_span(verb, kind=trace.SpanKind.CLIENT)
    span.set_attribute("db.system", "postgresql")
    # Statements carry placeholders only; parameter values are never recorded.
    span.set_attribute("db.statement", statement[:_MAX_STATEMENT_CHARS])
    context._observability_span = span


def _after_cursor_execute(
    conn: Any, cursor: Any, statement: str, parameters: Any, context: Any, executemany: bool
) -> None:
    span = getattr(context, "_observability_span", None)
    if span is not None:
        span.end()


def _do_connect(dialect: Any, conn_rec: Any, cargs: Any, cparams: Any) -> Any:
    """Open a new database connection inside a span.

    Opening one costs a DNS lookup, TCP and TLS, none of which shows up in the
    statement spans; a slow request with a gap before its first query shows it here.
    """
    tracer = _tracer()
    if tracer is None:
        return None  # SQLAlchemy connects as usual
    with tracer.start_as_current_span(
        "db.connect",
        kind=trace.SpanKind.CLIENT,
        record_exception=False,
        set_status_on_exception=False,
    ) as span:
        span.set_attribute("db.system", "postgresql")
        try:
            return dialect.connect(*cargs, **cparams)
        except Exception as exc:
            _mark_error(span, exc)
            raise


def _handle_error(exception_context: Any) -> None:
    context = exception_context.execution_context
    span = getattr(context, "_observability_span", None)
    if span is not None:
        _mark_error(span, exception_context.original_exception)
        span.end()


def _tracer() -> trace.Tracer | None:
    return _cached_tracer


def configure_tracing(
    settings: Settings, *, exporter: SpanExporter | None = None, app: FastAPI | None = None
) -> None:
    """Instrument the app and database. No-op when tracing is disabled and no exporter given."""
    global _provider
    shutdown_tracing()
    if exporter is None and not settings.OTEL_ENABLED:
        return

    from src.shared.database import engine

    if app is None:
        from src.main import app as default_app

        app = default_app

    provider = TracerProvider(
        resource=Resource.create(
            {
                "service.name": SERVICE_NAME,
                "service.version": SERVICE_VERSION,
                "deployment.environment": settings.ENVIRONMENT,
            }
        ),
        sampler=ParentBased(TraceIdRatioBased(settings.OTEL_TRACES_SAMPLER_RATIO)),
    )
    if exporter is not None:
        provider.add_span_processor(SimpleSpanProcessor(exporter))
    else:
        provider.add_span_processor(
            BatchSpanProcessor(
                OTLPSpanExporter(endpoint=settings.OTEL_EXPORTER_OTLP_ENDPOINT, insecure=True)
            )
        )
    _provider = provider
    global _cached_tracer
    _cached_tracer = provider.get_tracer(__name__)
    global _instrumented_app
    FastAPIInstrumentor.instrument_app(
        app, tracer_provider=provider, server_request_hook=_mask_url_attributes
    )
    _instrumented_app = app
    # instrument_app only wraps the *next* stack build; rebuild a stack that already exists
    # (a running app), but never start an app that is still being assembled.
    if app.middleware_stack is not None:
        app.middleware_stack = app.build_middleware_stack()
    global _instrumented_engine
    _instrumented_engine = engine.sync_engine
    event.listen(_instrumented_engine, "before_cursor_execute", _before_cursor_execute)
    event.listen(_instrumented_engine, "after_cursor_execute", _after_cursor_execute)
    event.listen(_instrumented_engine, "handle_error", _handle_error)
    event.listen(_instrumented_engine, "do_connect", _do_connect)
    # Outgoing HTTP made with `requests`: Firebase Admin's calls to Google.
    RequestsInstrumentor().instrument(tracer_provider=provider)


def shutdown_tracing() -> None:
    global _provider
    if _provider is None:
        return
    global _instrumented_app
    if _instrumented_app is not None:
        FastAPIInstrumentor.uninstrument_app(_instrumented_app)
        _instrumented_app = None
    global _instrumented_engine
    if _instrumented_engine is not None:
        event.remove(_instrumented_engine, "before_cursor_execute", _before_cursor_execute)
        event.remove(_instrumented_engine, "after_cursor_execute", _after_cursor_execute)
        event.remove(_instrumented_engine, "handle_error", _handle_error)
        event.remove(_instrumented_engine, "do_connect", _do_connect)
        _instrumented_engine = None
    RequestsInstrumentor().uninstrument()
    _provider.shutdown()
    _provider = None
    global _cached_tracer
    _cached_tracer = None


def current_trace_id() -> str | None:
    context = trace.get_current_span().get_span_context()
    return format(context.trace_id, "032x") if context.is_valid else None


def add_span_event(name: str, attributes: dict[str, Any] | None = None) -> None:
    trace.get_current_span().add_event(name, attributes or {})


def _mark_error(span: Span, exc: BaseException) -> None:
    """Mark ``span`` failed without recording exception text, which can carry PII.

    Expected failures (AppException) record their stable code, message and masked
    details. Anything else records only the exception type and SQLSTATE: a database
    error message can quote the offending row values.
    """
    attributes: dict[str, Any] = {"exception.type": type(exc).__qualname__}
    if isinstance(exc, AppException):
        description = exc.code
        span.set_attribute("error.code", exc.code)
        span.set_attribute("error.message", exc.message)
        if exc.details:
            span.set_attribute(
                "error.details", json.dumps(redact(exc.details), default=str)[:_MAX_DETAILS_CHARS]
            )
        attributes["error.code"] = exc.code
    else:
        description = type(exc).__qualname__
        sqlstate = getattr(exc, "sqlstate", None) or getattr(
            getattr(exc, "orig", None), "sqlstate", None
        )
        if isinstance(sqlstate, str):
            attributes["db.sqlstate"] = sqlstate
    span.add_event("exception", attributes)
    span.set_status(Status(StatusCode.ERROR, description))


def mark_current_span_error(exc: BaseException) -> None:
    """Mark the active span (the request span, in an exception handler) as failed."""
    span = trace.get_current_span()
    if span.is_recording():
        _mark_error(span, exc)


_SENSITIVE_QUERY_PARAM = re.compile(
    r"(?i)(?<![A-Za-z0-9_])(" + "|".join(sorted(SENSITIVE_KEYS)) + r")=[^&#\s]*"
)


def _mask_url_attributes(span: Span | None, scope: dict[str, Any]) -> None:
    """Server request hook: mask sensitive query parameters on the request span.

    The instrumentation records the URL / target with its raw (sometimes decoded)
    query string, so every string attribute is scanned instead of guessing key names.
    """
    if span is None or not span.is_recording():
        return
    for key, value in list((getattr(span, "attributes", None) or {}).items()):
        if isinstance(value, str) and "=" in value:
            masked = _SENSITIVE_QUERY_PARAM.sub(rf"\1={MASK}", value)
            if masked != value:
                span.set_attribute(key, masked)


def traced(name: str) -> Callable[[Callable[P, R]], Callable[P, R]]:
    """Wrap a sync or async callable in a span; passthrough when tracing is off."""

    def decorator(fn: Callable[P, R]) -> Callable[P, R]:
        if inspect.iscoroutinefunction(fn):
            async_fn = cast(Callable[P, Awaitable[Any]], fn)

            @functools.wraps(fn)
            async def async_wrapper(*args: P.args, **kwargs: P.kwargs) -> Any:
                tracer = _tracer()
                if tracer is None:
                    return await async_fn(*args, **kwargs)
                with tracer.start_as_current_span(
                    name, record_exception=False, set_status_on_exception=False
                ) as span:
                    try:
                        return await async_fn(*args, **kwargs)
                    except Exception as exc:
                        _mark_error(span, exc)
                        raise

            return cast(Callable[P, R], async_wrapper)

        @functools.wraps(fn)
        def sync_wrapper(*args: P.args, **kwargs: P.kwargs) -> R:
            tracer = _tracer()
            if tracer is None:
                return fn(*args, **kwargs)
            with tracer.start_as_current_span(
                name, record_exception=False, set_status_on_exception=False
            ) as span:
                try:
                    return fn(*args, **kwargs)
                except Exception as exc:
                    _mark_error(span, exc)
                    raise

        return sync_wrapper

    return decorator
