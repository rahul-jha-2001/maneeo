import uuid

import pytest
from httpx import AsyncClient

from src.identity.phone import normalize_in_phone
from src.shared.errors import Unprocessable


@pytest.mark.parametrize(
    "raw",
    [
        "9876543210",
        "+91 98765 43210",
        "+91-98765-43210",
        "098765 43210",
        "919876543210",
    ],
)
def test_normalize_in_phone(raw: str) -> None:
    assert normalize_in_phone(raw) == "+919876543210"


def test_normalize_rejects_short() -> None:
    with pytest.raises(Unprocessable) as exc_info:
        normalize_in_phone("12345")
    assert exc_info.value.code == "invalid_phone"


async def test_session_creates_user_once(client: AsyncClient) -> None:
    headers = {"Authorization": "Bearer fake-token:uid-1:+919876543210"}
    r1 = await client.post("/api/auth/session", headers=headers)
    assert r1.status_code == 200
    r2 = await client.post("/api/auth/session", headers=headers)
    assert r2.status_code == 200
    assert r1.json()["user_id"] == r2.json()["user_id"]
    assert r1.json()["phone_number"] == "+919876543210"
    assert r1.json()["premises"] == []


async def test_route_without_session_is_401(client: AsyncClient) -> None:
    headers = {"Authorization": "Bearer fake-token:uid-fresh:+919876500099"}
    r = await client.get(f"/api/premises/{uuid.uuid4()}", headers=headers)
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "account_not_found"
