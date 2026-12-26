import json
import re
import time
import uuid
from typing import Any

from opentelemetry import trace
from starlette.datastructures import Headers
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from src.shared.config import get_settings
from src.shared.observability.logging import (
    bind_request_context,
    clear_request_context,
    get_logger,
)
from src.shared.observability.redaction import redact

REQUEST_ID_PATTERN = re.compile(r"^[A-Za-z0-9._:-]{1,128}$")
MAX_RECORDED_BODY_BYTES = 8192
_MUTATING_METHODS = frozenset({"POST", "PUT", "PATCH", "DELETE"})

logger = get_logger(__name__)


def _request_id(headers: Headers) -> str:
    supplied = headers.get("x-request-id", "").strip()
    return supplied if REQUEST_ID_PATTERN.fullmatch(supplied) else str(uuid.uuid4())


def _level_for(status: int) -> str:
    if status >= 500:
        return "error"
    if status >= 400:
        return "warning"
    return "info"


def _parse_json_body(raw: bytes) -> Any | None:
    try:
        return redact(json.loads(raw.decode("utf-8")))
    except (UnicodeDecodeError, ValueError):
        return None


class RequestContextMiddleware:
    """Pure ASGI middleware: request id, log context, one request.completed event."""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        headers = Headers(scope=scope)
        request_id = _request_id(headers)
        scope.setdefault("state", {})["request_id"] = request_id
        clear_request_context()
        bind_request_context(request_id=request_id, method=scope["method"])
        trace.get_current_span().set_attribute("request_id", request_id)

        content_type = headers.get("content-type", "")
        content_length = headers.get("content-length")
        size = int(content_length) if content_length and content_length.isdigit() else None
        recorded_body: bytes | None = None
        if (
            scope["method"] in _MUTATING_METHODS
            and not scope["path"].startswith("/whatsapp/")
            and content_type.split(";")[0].strip().lower() == "application/json"
            and size is not None
            and size <= MAX_RECORDED_BODY_BYTES
        ):
            receive, recorded_body = await _buffer_body(receive)

        status = 500
        started = time.perf_counter()

        async def send_wrapper(message: Message) -> None:
            nonlocal status
            if message["type"] == "http.response.start":
                status = message["status"]
                # Handlers may already have set it; keep exactly one.
                response_headers = [
                    header
                    for header in message.get("headers", [])
                    if header[0].lower() != b"x-request-id"
                ]
                response_headers.append((b"x-request-id", request_id.encode("latin-1")))
                message = {**message, "headers": response_headers}
            if message["type"] == "http.response.start" and scope["path"].startswith(
                ("/whatsapp/onboarding", "/api/v1/stores/current/whatsapp")
            ):
                message["headers"] = [
                    (k, v) for k, v in message["headers"] if k.lower() != b"cache-control"
                ] + [(b"cache-control", b"no-store")]
            await send(message)

        try:
            await self.app(scope, receive, send_wrapper)
        except Exception:
            status = 500
            raise
        finally:
            route = scope.get("route")
            fields: dict[str, Any] = {
                "status": status,
                "route": getattr(route, "path", scope["path"]),
                "duration_ms": round((time.perf_counter() - started) * 1000, 2),
                "request_content_type": content_type or None,
                "request_size": size,
            }

            if recorded_body is not None:
                parsed = _parse_json_body(recorded_body)
                if parsed is not None:
                    if get_settings().LOG_REQUEST_BODIES:
                        fields["request_body"] = parsed
                    elif isinstance(parsed, dict):
                        # Production: field names only, never values.
                        fields["request_fields"] = sorted(parsed)
            getattr(logger, _level_for(status))("request.completed", **fields)


async def _buffer_body(receive: Receive) -> tuple[Receive, bytes | None]:
    """Read a small body once and replay the exact same messages to the app.

    Returns ``None`` for the body when the client disconnected before sending all of it,
    so a truncated body is never logged (the disconnect is replayed too).
    """
    messages: list[Message] = []
    chunks: list[bytes] = []
    complete = False
    while True:
        message = await receive()
        messages.append(message)
        if message["type"] != "http.request":
            break
        chunks.append(message.get("body", b""))
        if not message.get("more_body", False):
            complete = True
            break

    pending = list(messages)

    async def replay() -> Message:
        if pending:
            return pending.pop(0)
        return await receive()

    return replay, (b"".join(chunks) if complete else None)
