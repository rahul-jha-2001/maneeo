import re

from httpx import AsyncClient

from src.premises.slugs import SLUG_RE, make_slug
from tests.conftest import auth_headers, create_premises


async def test_create_premises_makes_owner(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543210")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Sharma Medical Store",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
            "district": "Lucknow",
        },
    )
    assert r.status_code == 201
    body = r.json()
    assert body["slug"] == "sharma-medical-store"

    sess = await client.post("/api/auth/session", headers=headers)
    assert sess.status_code == 200
    premises_list = sess.json()["premises"]
    assert len(premises_list) == 1
    assert premises_list[0]["id"] == body["id"]
    assert premises_list[0]["role"] == "owner"


def test_make_slug_hindi_name() -> None:
    s = make_slug("श्री राम मेडिकल")
    assert re.fullmatch(SLUG_RE, s)
    assert s.startswith("pharmacy-")


def test_make_slug_ascii() -> None:
    assert make_slug("Sharma Medical Store!") == "sharma-medical-store"


async def test_reserved_slug_rejected(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543211")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Admin Store",
            "slug": "admin",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "invalid_slug"


async def test_duplicate_slug_is_409(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543212")
    await create_premises(client, headers, name="Store One", slug="my-pharmacy")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Store Two",
            "slug": "my-pharmacy",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "slug_taken"


async def test_unknown_jurisdiction_422(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543213")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Mumbai Meds",
            "jurisdiction": "IN-MH",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 422
