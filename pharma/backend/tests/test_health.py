from httpx import AsyncClient


async def test_live(client: AsyncClient) -> None:
    r = await client.get("/health/live")
    assert r.status_code == 200
    assert r.json() == {"status": "live"}


async def test_ready_touches_db(client: AsyncClient) -> None:
    r = await client.get("/health/ready")
    assert r.status_code == 200
    assert r.json() == {"status": "ready"}


async def test_unknown_route_uses_error_shape(client: AsyncClient) -> None:
    r = await client.get("/api/nope")
    assert r.status_code == 404
    body = r.json()
    assert "error" in body
    assert set(body["error"].keys()) == {"code", "message", "details"}
    assert body["error"]["code"] == "not_found"


def test_metadata_schema_is_pharma() -> None:
    from src.shared.models import Base

    assert Base.metadata.schema == "pharma"
