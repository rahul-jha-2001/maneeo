import re
from collections.abc import Iterator

import pytest
from httpx import AsyncClient

from src.premises import router as premises_router_mod
from src.premises.slugs import SLUG_RE, make_slug, new_slug
from tests.conftest import auth_headers, create_premises

# Six characters from an alphabet without 0/o, 1/l/i, so a code can be read
# out over the phone.
CODE = r"[abcdefghjkmnpqrstuvwxyz23456789]{6}"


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
    assert re.fullmatch(rf"sharma-medical-store-{CODE}", body["slug"])

    sess = await client.post("/api/auth/session", headers=headers)
    assert sess.status_code == 200
    premises_list = sess.json()["premises"]
    assert len(premises_list) == 1
    assert premises_list[0]["id"] == body["id"]
    assert premises_list[0]["role"] == "owner"


def test_make_slug_hindi_name() -> None:
    assert make_slug("श्री राम मेडिकल") == "pharmacy"


def test_make_slug_ascii() -> None:
    assert make_slug("Sharma Medical Store!") == "sharma-medical-store"


def test_new_slug_adds_a_readable_code() -> None:
    s = new_slug("Sharma Medical Store!")
    assert re.fullmatch(rf"sharma-medical-store-{CODE}", s)
    assert re.fullmatch(SLUG_RE, s)
    assert re.fullmatch(rf"pharmacy-{CODE}", new_slug("श्री राम मेडिकल"))


def test_new_slug_stays_within_the_length_limit() -> None:
    s = new_slug("Very Long Name " * 10)
    assert len(s) <= 60
    assert re.fullmatch(SLUG_RE, s)


async def test_same_name_shops_get_different_links(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543215")
    one = await create_premises(client, headers, name="Sharma Medical Store")
    two = await create_premises(client, headers, name="Sharma Medical Store")
    assert one["slug"] != two["slug"]
    for shop in (one, two):
        assert re.fullmatch(rf"sharma-medical-store-{CODE}", shop["slug"])


def _codes(*slugs: str) -> Iterator[str]:
    yield from slugs


async def test_a_link_taken_while_saving_is_retried(
    client: AsyncClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    headers = await auth_headers(client, "+919876543216")
    taken = await create_premises(client, headers, slug="sharma-medical-store-aaaaaa")
    picks = _codes(taken["slug"], "sharma-medical-store-bbbbbb")
    monkeypatch.setattr(premises_router_mod, "new_slug", lambda _name: next(picks))

    async def never_exists(*_args: object) -> bool:
        return False

    # The existence check passes, as it would when another shop takes the
    # same link between the check and the save.
    monkeypatch.setattr(premises_router_mod, "_slug_exists", never_exists)
    shop = await create_premises(client, headers, name="Sharma Medical Store")
    assert shop["slug"] == "sharma-medical-store-bbbbbb"


async def test_a_chosen_link_taken_while_saving_is_409(
    client: AsyncClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    headers = await auth_headers(client, "+919876543217")
    await create_premises(client, headers, slug="my-chosen-link")
    other = await create_premises(client, headers, name="Other Store")

    async def never_exists(*_args: object) -> bool:
        return False

    monkeypatch.setattr(premises_router_mod, "_slug_exists", never_exists)
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Third",
            "slug": "my-chosen-link",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "slug_taken"

    r = await client.patch(
        f"/api/premises/{other['id']}", headers=headers, json={"slug": "my-chosen-link"}
    )
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "slug_taken"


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
