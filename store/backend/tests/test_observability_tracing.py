import uuid
from collections.abc import Iterator

import pytest
from httpx import ASGITransport, AsyncClient
from opentelemetry.sdk.trace import ReadableSpan
from opentelemetry.sdk.trace.export.in_memory_span_exporter import InMemorySpanExporter
from opentelemetry.trace import SpanKind, StatusCode

from src.main import app
from src.shared.config import get_settings
from src.shared.observability.tracing import configure_tracing, shutdown_tracing, traced
from tests.conftest import bootstrap_test_store


@pytest.fixture
def spans() -> Iterator[InMemorySpanExporter]:
    exporter = InMemorySpanExporter()
    configure_tracing(get_settings(), exporter=exporter)
    yield exporter
    shutdown_tracing()


def _client() -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://test")


async def _draft_bill_with_one_line(
    client: AsyncClient, headers: dict[str, str], stock: int = 10
) -> tuple[str, int]:
    product = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": "Trace Rice",
            "cost_price_paise": 6000,
            "default_selling_price_paise": 10000,
            "base_unit": "piece",
            "opening_stock_base_quantity": stock,
            "selling_options": [
                {
                    "label": "1 pc",
                    "base_units_per_input_unit": 1,
                    "price_paise": 10000,
                    "priced_base_quantity": 1,
                }
            ],
        },
    )
    option_id = product.json()["selling_options"][0]["id"]
    draft = await client.post(
        "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
    )
    bill_id = draft.json()["id"]
    line = await client.post(
        f"/api/v1/bills/{bill_id}/lines",
        headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"selling_option_id": option_id, "base_quantity": 1},
    )
    return str(bill_id), int(line.json()["version"])


def _by_name(exporter: InMemorySpanExporter, name: str) -> list[ReadableSpan]:
    return [s for s in exporter.get_finished_spans() if s.name == name]


async def test_checkout_trace_contains_http_service_and_sql_spans(
    spans: InMemorySpanExporter,
) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        bill_id, version = await _draft_bill_with_one_line(client, headers)
        spans.clear()
        res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 10000},
        )

    assert res.status_code == 200, res.text
    service_span = _by_name(spans, "CheckoutService.checkout")[0]
    trace_spans = [
        s
        for s in spans.get_finished_spans()
        if s.context is not None
        and service_span.context is not None
        and s.context.trace_id == service_span.context.trace_id
    ]
    assert any(s.kind == SpanKind.SERVER for s in trace_spans)
    sql = [
        s
        for s in trace_spans
        if s.attributes and ("db.statement" in s.attributes or "db.query.text" in s.attributes)
    ]
    assert sql, sorted({s.name for s in spans.get_finished_spans()})


async def test_traced_marks_span_error_with_app_exception_code(
    spans: InMemorySpanExporter,
) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        draft = await client.post(
            "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
        )
        spans.clear()
        res = await client.post(
            f"/api/v1/bills/{draft.json()['id']}/checkout",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 10000},
        )

    assert res.json()["error"]["code"] == "empty_bill"
    span = _by_name(spans, "CheckoutService.checkout")[0]
    assert span.status.status_code == StatusCode.ERROR
    assert span.attributes is not None
    assert span.attributes["error.code"] == "empty_bill"


async def test_traced_is_passthrough_when_disabled() -> None:
    shutdown_tracing()

    @traced("sync.work")
    def sync_work(value: int) -> int:
        return value + 1

    @traced("async.work")
    async def async_work(value: int) -> int:
        return value + 1

    assert sync_work(1) == 2
    assert await async_work(1) == 2


async def test_request_id_attribute_on_request_span(spans: InMemorySpanExporter) -> None:
    async with _client() as client:
        await client.get("/health/live", headers={"X-Request-ID": "trace-req-1"})

    server = [s for s in spans.get_finished_spans() if s.kind == SpanKind.SERVER]
    assert server
    assert server[0].attributes is not None
    assert server[0].attributes["request_id"] == "trace-req-1"


def test_configuring_tracing_does_not_start_an_unstarted_app() -> None:
    from fastapi import FastAPI
    from starlette.middleware.gzip import GZipMiddleware

    fresh = FastAPI()
    configure_tracing(get_settings(), exporter=InMemorySpanExporter(), app=fresh)
    try:
        fresh.add_middleware(GZipMiddleware)  # raises if tracing started the app
    finally:
        shutdown_tracing()


def _all_span_text(exporter: InMemorySpanExporter) -> str:
    parts: list[str] = []
    for span in exporter.get_finished_spans():
        parts.append(repr(dict(span.attributes or {})))
        parts.append(span.status.description or "")
        parts.extend(repr(dict(event.attributes or {})) for event in span.events)
    return "\n".join(parts)


async def test_server_span_url_masks_sensitive_query_parameters(
    spans: InMemorySpanExporter,
) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        spans.clear()
        await client.get("/api/v1/customers/lookup?phone_number=%2B919876543210", headers=headers)

    assert [s for s in spans.get_finished_spans() if s.kind == SpanKind.SERVER]
    assert "9876543210" not in _all_span_text(spans)


async def test_unexpected_exception_text_is_not_recorded_on_spans(
    spans: InMemorySpanExporter,
) -> None:
    @traced("boom.work")
    def boom() -> None:
        raise ValueError("duplicate key (phone_number)=(+919876543210)")

    with pytest.raises(ValueError):
        boom()

    span = _by_name(spans, "boom.work")[0]
    assert span.status.status_code == StatusCode.ERROR
    assert "9876543210" not in _all_span_text(spans)
    assert "ValueError" in _all_span_text(spans)


async def test_failing_sql_does_not_record_the_database_error_message(
    spans: InMemorySpanExporter,
) -> None:
    from sqlalchemy import text
    from sqlalchemy.exc import DBAPIError

    from src.shared.database import async_session_factory

    async with async_session_factory() as session:
        with pytest.raises(DBAPIError):
            await session.execute(text("SELECT CAST(:v AS integer)"), {"v": "secret-value"})

    assert "secret-value" not in _all_span_text(spans)


async def test_app_exception_outside_traced_code_marks_the_server_span(
    spans: InMemorySpanExporter,
) -> None:
    async with _client() as client:
        res = await client.get("/api/v1/products")

    code = res.json()["error"]["code"]
    server = [s for s in spans.get_finished_spans() if s.kind == SpanKind.SERVER][0]
    assert server.status.status_code == StatusCode.ERROR
    assert server.attributes is not None
    assert server.attributes["error.code"] == code
    assert server.attributes["error.message"]


async def test_tracer_is_created_once_per_configuration(spans: InMemorySpanExporter) -> None:
    from src.shared.observability import tracing

    assert tracing._tracer() is tracing._tracer()


async def test_new_database_connections_get_a_connect_span(
    spans: InMemorySpanExporter,
) -> None:
    from src.shared.database import engine

    await engine.dispose()  # the next request has to open a fresh connection
    async with _client() as client:
        await bootstrap_test_store(client)

    connects = _by_name(spans, "db.connect")
    assert connects, "opening a connection should be traced"
    request = next(s for s in spans.get_finished_spans() if s.name == "POST /api/v1/auth/bootstrap")
    assert connects[0].context.trace_id == request.context.trace_id
    assert connects[0].kind == SpanKind.CLIENT


def test_outgoing_requests_calls_are_traced(spans: InMemorySpanExporter) -> None:
    import requests
    from requests.adapters import BaseAdapter

    class _Offline(BaseAdapter):
        def send(self, request, **_kwargs):  # type: ignore[no-untyped-def,override]
            response = requests.Response()
            response.status_code = 200
            response.request = request
            response.url = request.url
            return response

        def close(self) -> None:
            pass

    session = requests.Session()
    session.mount("https://", _Offline())
    session.get("https://www.googleapis.com/robot/v1/metadata/x509/securetoken")

    (span,) = [s for s in spans.get_finished_spans() if s.kind == SpanKind.CLIENT]
    attributes = dict(span.attributes or {})
    assert "www.googleapis.com" in str(attributes)


async def test_token_check_is_traced_inside_the_request(
    spans: InMemorySpanExporter, monkeypatch: pytest.MonkeyPatch
) -> None:
    import time

    import firebase_admin.auth

    from src.identity.firebase import AdminSdkTokenVerifier, get_token_verifier

    def verify(token: str, **_kwargs: object) -> dict[str, object]:
        _, uid, phone = token.split(":")
        return {"uid": uid, "phone_number": phone, "exp": time.time() + 3600}

    monkeypatch.setattr(firebase_admin.auth, "verify_id_token", verify)
    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True
    app.dependency_overrides[get_token_verifier] = lambda: verifier
    try:
        async with _client() as client:
            _, _, headers = await bootstrap_test_store(client)
            spans.clear()
            res = await client.get("/api/v1/auth/me", headers=headers)
    finally:
        app.dependency_overrides.pop(get_token_verifier, None)

    assert res.status_code == 200, res.text
    (check,) = _by_name(spans, "auth.verify_token")
    request = next(s for s in spans.get_finished_spans() if s.name == "GET /api/v1/auth/me")
    # Verification runs in a worker thread; it must still land in the request's trace.
    assert check.context.trace_id == request.context.trace_id
    # An ordinary request is checked locally, without asking Firebase.
    assert (check.attributes or {}).get("auth.check_revoked") is False


async def test_webhook_verification_token_is_masked(spans: InMemorySpanExporter) -> None:
    async with _client() as client:
        await client.get("/whatsapp/webhook?hub.verify_token=sensitive-marker&hub.mode=subscribe")
    assert [s for s in spans.get_finished_spans() if s.kind == SpanKind.SERVER]
    assert "sensitive-marker" not in _all_span_text(spans)
