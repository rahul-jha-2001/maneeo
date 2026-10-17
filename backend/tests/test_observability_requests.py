import asyncio
import json
import uuid
from typing import Any

import pytest
from fastapi import APIRouter
from httpx import ASGITransport, AsyncClient

from src.main import app
from src.shared.config import get_settings
from tests.conftest import bootstrap_test_store
from tests.test_product_images import _create_product, _jpeg_bytes

Events = list[dict[str, Any]]


def _client(raise_app_exceptions: bool = True) -> AsyncClient:
    return AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=raise_app_exceptions),
        base_url="http://test",
    )


def _completed(events: Events, route: str | None = None) -> list[dict[str, Any]]:
    return [
        e
        for e in events
        if e["event"] == "request.completed" and (route is None or e.get("route") == route)
    ]


async def test_response_echoes_valid_request_id(log_events: Events) -> None:
    async with _client() as client:
        res = await client.get("/health/live", headers={"X-Request-ID": "abc-123"})

    assert res.headers["X-Request-ID"] == "abc-123"
    assert _completed(log_events)[0]["request_id"] == "abc-123"


@pytest.mark.parametrize("bad_id", ["has space", "a" * 129, "bad!char", "semi;colon", ""])
async def test_invalid_request_id_is_replaced(log_events: Events, bad_id: str) -> None:
    async with _client() as client:
        res = await client.get("/health/live", headers={"X-Request-ID": bad_id})

    returned = res.headers["X-Request-ID"]
    assert returned != bad_id
    assert uuid.UUID(returned)
    assert _completed(log_events)[0]["request_id"] == returned


async def test_one_completed_event_per_request_with_status_and_duration(
    log_events: Events,
) -> None:
    async with _client() as client:
        await client.get("/health/live")

    completed = _completed(log_events)
    assert len(completed) == 1
    event = completed[0]
    assert event["status"] == 200
    assert event["method"] == "GET"
    assert event["route"] == "/health/live"
    assert event["level"] == "info"
    assert event["duration_ms"] >= 0


async def test_rejected_request_logs_error_code(log_events: Events) -> None:
    async with _client() as client:
        res = await client.get("/api/v1/products")

    code = res.json()["error"]["code"]
    rejected = [e for e in log_events if e["event"] == "request.rejected"]
    assert len(rejected) == 1
    assert rejected[0]["error_code"] == code
    assert rejected[0]["level"] == "warning"
    completed = _completed(log_events)[0]
    assert completed["status"] == res.status_code
    assert completed["level"] == "warning"
    assert completed["request_id"] == rejected[0]["request_id"]


async def test_unhandled_exception_logs_failed_and_completed_500(log_events: Events) -> None:
    router = APIRouter()

    @router.get("/__test/boom")
    async def boom() -> None:
        raise RuntimeError("kaboom")

    app.include_router(router)
    try:
        async with _client(raise_app_exceptions=False) as client:
            res = await client.get("/__test/boom", headers={"X-Request-ID": "boom-1"})
    finally:
        app.router.routes[:] = [
            r for r in app.router.routes if getattr(r, "path", "") != "/__test/boom"
        ]

    assert res.status_code == 500
    failed = [e for e in log_events if e["event"] == "request.failed"]
    assert len(failed) == 1
    assert failed[0]["level"] == "error"
    assert failed[0]["request_id"] == "boom-1"
    assert "kaboom" in failed[0]["exception"]
    completed = _completed(log_events)[0]
    assert completed["status"] == 500
    assert completed["level"] == "error"


async def test_authenticated_request_binds_user_and_store(log_events: Events) -> None:
    async with _client() as client:
        _, store_id, headers = await bootstrap_test_store(client)
        log_events.clear()
        res = await client.get("/api/v1/products", headers=headers)

    assert res.status_code == 200
    event = _completed(log_events, "/api/v1/products")[0]
    assert event["store_id"] == store_id
    assert event["user_id"]
    assert event["role"] == "owner"


async def test_concurrent_requests_do_not_share_context(log_events: Events) -> None:
    async with _client() as client:
        _, store_id, headers = await bootstrap_test_store(client)
        log_events.clear()
        await asyncio.gather(
            client.get("/api/v1/products", headers={**headers, "X-Request-ID": "req-a"}),
            client.get("/health/live", headers={"X-Request-ID": "req-b"}),
        )

    by_id = {e["request_id"]: e for e in _completed(log_events)}
    assert by_id["req-a"]["store_id"] == store_id
    assert "store_id" not in by_id["req-b"]
    assert "user_id" not in by_id["req-b"]


async def test_request_body_recorded_only_when_enabled_and_masked(
    log_events: Events, monkeypatch: pytest.MonkeyPatch
) -> None:
    payload = {"display_name": "Asha", "phone_number": "+919876543210"}
    monkeypatch.setattr(get_settings(), "LOG_REQUEST_BODIES", True)
    async with _client() as client:
        await client.post("/api/v1/auth/bootstrap", json=payload)
    recorded = _completed(log_events, "/api/v1/auth/bootstrap")[0]
    assert recorded["request_body"] == {"display_name": "Asha", "phone_number": "***"}

    log_events.clear()
    monkeypatch.setattr(get_settings(), "LOG_REQUEST_BODIES", False)
    async with _client() as client:
        await client.post("/api/v1/auth/bootstrap", json=payload)
    assert "request_body" not in _completed(log_events, "/api/v1/auth/bootstrap")[0]


def _json_body_of_size(size: int) -> bytes:
    prefix, suffix = b'{"display_name": "', b'"}'
    return prefix + b"x" * (size - len(prefix) - len(suffix)) + suffix


@pytest.mark.parametrize(
    ("body", "recorded"),
    [
        (b'{"display_name": ', False),
        (b"\xff\xfe\x00not-utf8", False),
        (_json_body_of_size(8192), True),
        (_json_body_of_size(8193), False),
    ],
)
async def test_body_recording_skips_invalid_json_and_oversize(
    log_events: Events, monkeypatch: pytest.MonkeyPatch, body: bytes, recorded: bool
) -> None:
    monkeypatch.setattr(get_settings(), "LOG_REQUEST_BODIES", True)
    async with _client() as client:
        res = await client.post(
            "/api/v1/auth/bootstrap", content=body, headers={"Content-Type": "application/json"}
        )

    assert res.status_code < 500
    event = _completed(log_events, "/api/v1/auth/bootstrap")[0]
    assert ("request_body" in event) is recorded
    assert event["request_size"] == len(body)


async def test_multipart_upload_logs_only_type_and_size(
    log_events: Events, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(get_settings(), "LOG_REQUEST_BODIES", True)
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        product_id = await _create_product(client, headers)
        log_events.clear()
        res = await client.post(
            f"/api/v1/products/{product_id}/images",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            files={"file": ("p.jpg", _jpeg_bytes(), "image/jpeg")},
        )

    assert res.status_code == 201, res.text
    event = _completed(log_events)[0]
    assert event["request_content_type"].startswith("multipart/form-data")
    assert event["request_size"] > 0
    assert "request_body" not in event
    assert json.dumps(event)


async def test_error_responses_carry_a_single_request_id_header(log_events: Events) -> None:
    async with _client() as client:
        rejected = await client.get("/api/v1/products", headers={"X-Request-ID": "dup-1"})
        _, _, headers = await bootstrap_test_store(client)
        invalid = await client.get(
            "/api/v1/products?limit=not-a-number", headers={**headers, "X-Request-ID": "dup-2"}
        )

    assert rejected.status_code == 401
    assert rejected.headers.get_list("X-Request-ID") == ["dup-1"]
    assert invalid.status_code == 422
    assert invalid.headers.get_list("X-Request-ID") == ["dup-2"]


async def test_production_summary_records_field_names_never_values(
    log_events: Events, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(get_settings(), "LOG_REQUEST_BODIES", False)
    async with _client() as client:
        await client.post(
            "/api/v1/auth/bootstrap",
            json={"display_name": "Asha", "phone_number": "+919876543210"},
        )

    event = _completed(log_events, "/api/v1/auth/bootstrap")[0]
    assert event["request_fields"] == ["display_name", "phone_number"]
    assert "request_body" not in event
    assert "Asha" not in repr(log_events)
    assert "9876543210" not in repr(log_events)


async def test_partial_body_is_not_replayed_as_complete_after_disconnect() -> None:
    from starlette.types import Message

    from src.shared.observability.middleware import _buffer_body

    incoming: list[Message] = [
        {"type": "http.request", "body": b'{"a":', "more_body": True},
        {"type": "http.disconnect"},
    ]

    async def receive() -> Message:
        return incoming.pop(0)

    replay, body = await _buffer_body(receive)

    assert body is None
    assert await replay() == {"type": "http.request", "body": b'{"a":', "more_body": True}
    assert await replay() == {"type": "http.disconnect"}
