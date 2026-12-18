import uuid

import pytest
from httpx import AsyncClient
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.identity.phone import normalize_in_phone
from src.shared.errors import Unprocessable
from tests.conftest import create_premises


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


async def test_same_phone_with_new_firebase_uid_keeps_the_user_and_their_shops(
    client: AsyncClient,
) -> None:
    # A Firebase account can be deleted and recreated for the same phone, or the
    # emulator restarted. The phone is the identity: the user, and their shops,
    # must carry over instead of the insert failing on the unique phone number.
    old = {"Authorization": "Bearer fake-token:uid-old:+919812300011"}
    r1 = await client.post("/api/auth/session", headers=old)
    assert r1.status_code == 200
    premises = await create_premises(client, old)

    new = {"Authorization": "Bearer fake-token:uid-new:+919812300011"}
    r2 = await client.post("/api/auth/session", headers=new)
    assert r2.status_code == 200, r2.text
    assert r2.json()["user_id"] == r1.json()["user_id"]
    assert [p["id"] for p in r2.json()["premises"]] == [premises["id"]]

    r3 = await client.get(f"/api/premises/{premises['id']}", headers=new)
    assert r3.status_code == 200
    # The old Firebase account no longer maps to this user.
    r4 = await client.get(f"/api/premises/{premises['id']}", headers=old)
    assert r4.status_code == 401


async def test_disabled_user_cannot_return_through_a_new_firebase_uid(
    client: AsyncClient, db: AsyncSession
) -> None:
    old = {"Authorization": "Bearer fake-token:uid-old2:+919812300022"}
    assert (await client.post("/api/auth/session", headers=old)).status_code == 200
    await db.execute(
        update(User).where(User.phone_number == "+919812300022").values(is_active=False)
    )
    await db.commit()

    new = {"Authorization": "Bearer fake-token:uid-new2:+919812300022"}
    r = await client.post("/api/auth/session", headers=new)
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "user_disabled"
