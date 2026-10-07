import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app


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
