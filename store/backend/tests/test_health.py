import logging
from types import TracebackType

import pytest
from httpx import ASGITransport, AsyncClient
from starlette.requests import Request

from src.main import app, generic_exception_handler


@pytest.mark.asyncio
async def test_health_live() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.get("/health/live")
        assert response.status_code == 200
        assert response.json() == {"status": "live"}
        assert "x-request-id" in response.headers


@pytest.mark.asyncio
async def test_health_ready() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.get("/health/ready")
        assert response.status_code == 200
        assert response.json() == {"status": "ready"}
        assert "x-request-id" in response.headers


@pytest.mark.asyncio
async def test_custom_request_id_preserved() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.get(
            "/health/live",
            headers={"X-Request-ID": "custom-request-id-123"},
        )
        assert response.status_code == 200
        assert response.headers["x-request-id"] == "custom-request-id-123"


@pytest.mark.asyncio
async def test_readiness_failure_does_not_expose_database_diagnostics(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    class BrokenSessionContext:
        async def __aenter__(self) -> None:
            raise RuntimeError("postgresql://admin:private-password@database.internal/retail")

        async def __aexit__(
            self,
            exc_type: type[BaseException] | None,
            exc: BaseException | None,
            traceback: TracebackType | None,
        ) -> bool:
            return False

    monkeypatch.setattr(
        "src.main.async_session_factory",
        lambda: BrokenSessionContext(),
    )

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.get("/health/ready")

    assert response.status_code == 503
    assert response.json() == {
        "status": "unhealthy",
        "reason": "Database readiness check failed",
    }
    assert "private-password" not in response.text


@pytest.mark.asyncio
async def test_unexpected_errors_are_logged_with_request_id(
    caplog: pytest.LogCaptureFixture,
) -> None:
    request = Request(
        {
            "type": "http",
            "http_version": "1.1",
            "method": "GET",
            "scheme": "http",
            "path": "/failing-route",
            "raw_path": b"/failing-route",
            "query_string": b"",
            "headers": [],
            "client": ("127.0.0.1", 1234),
            "server": ("test", 80),
        }
    )
    request.state.request_id = "request-log-correlation-id"

    with caplog.at_level(logging.ERROR, logger="src.main"):
        response = await generic_exception_handler(
            request,
            RuntimeError("private internal diagnostic"),
        )

    assert response.status_code == 500
    assert "private internal diagnostic" not in bytes(response.body).decode()
    assert any("request-log-correlation-id" in record.getMessage() for record in caplog.records)
