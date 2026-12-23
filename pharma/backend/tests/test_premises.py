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
            "owner_name": "Rajesh Sharma",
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
            "owner_name": "Rajesh Sharma",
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
            "owner_name": "Rajesh Sharma",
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
            "owner_name": "Rajesh Sharma",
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
            "owner_name": "Rajesh Sharma",
            "jurisdiction": "IN-MH",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 422


async def test_create_without_owner_name_422(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543220")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "No Owner Store",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 422


@pytest.mark.parametrize("bad_name", ["", "   ", "A", "  A  "])
async def test_create_with_blank_or_short_owner_name_422(
    client: AsyncClient, bad_name: str
) -> None:
    headers = await auth_headers(client, "+919876543221")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Bad Owner Store",
            "owner_name": bad_name,
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 422


async def test_create_trims_and_returns_owner_name(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543222")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Trimmed Owner Store",
            "owner_name": "  Rajesh Kumar Sharma  ",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["owner_name"] == "Rajesh Kumar Sharma"

    fetched = await client.get(f"/api/premises/{body['id']}", headers=headers)
    assert fetched.status_code == 200
    assert fetched.json()["owner_name"] == "Rajesh Kumar Sharma"


async def test_update_owner_name_and_reject_blank(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543223")
    shop = await create_premises(client, headers, owner_name="Initial Owner")
    pid = shop["id"]

    updated = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"owner_name": "  Updated Proprietor  "},
    )
    assert updated.status_code == 200, updated.text
    assert updated.json()["owner_name"] == "Updated Proprietor"

    for bad_name in ("", "   ", "X", None):
        r = await client.patch(
            f"/api/premises/{pid}",
            headers=headers,
            json={"owner_name": bad_name},
        )
        assert r.status_code == 422, f"expected 422 for {bad_name!r}, got {r.status_code}"

    # Updating an unrelated field keeps owner_name intact.
    other = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"city": "Varanasi"},
    )
    assert other.status_code == 200
    assert other.json()["owner_name"] == "Updated Proprietor"


async def test_create_premises_valid_and_trimmed_pincode(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543230")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Pin Valid Store",
            "owner_name": "Rajesh Sharma",
            "pincode": "  226001  ",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 201, r.text
    assert r.json()["pincode"] == "226001"


@pytest.mark.parametrize("bad_pin", ["22600", "2260011", "026001", "abc123", "226 001"])
async def test_create_premises_invalid_pincode_422(client: AsyncClient, bad_pin: str) -> None:
    headers = await auth_headers(client, "+919876543231")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Pin Bad Store",
            "owner_name": "Rajesh Sharma",
            "pincode": bad_pin,
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 422, f"expected 422 for {bad_pin!r}, got {r.status_code}"


async def test_create_premises_blank_pincode_stored_as_null(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543232")
    r = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Pin Blank Store",
            "owner_name": "Rajesh Sharma",
            "pincode": "",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r.status_code == 201, r.text
    assert r.json()["pincode"] is None

    r_ws = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Pin Spaces Store",
            "owner_name": "Rajesh Sharma",
            "pincode": "   ",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r_ws.status_code == 201, r_ws.text
    assert r_ws.json()["pincode"] is None


async def test_update_premises_pincode_validation_and_clear(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543233")
    shop = await create_premises(client, headers, pincode="226001")
    pid = shop["id"]

    updated = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"pincode": " 221001 "},
    )
    assert updated.status_code == 200, updated.text
    assert updated.json()["pincode"] == "221001"

    for bad_pin in ("22600", "2260011", "026001", "abc123", "226 001"):
        r = await client.patch(
            f"/api/premises/{pid}",
            headers=headers,
            json={"pincode": bad_pin},
        )
        assert r.status_code == 422, f"expected 422 for {bad_pin!r}, got {r.status_code}"

    cleared = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"pincode": ""},
    )
    assert cleared.status_code == 200, cleared.text
    assert cleared.json()["pincode"] is None

    re_set = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"pincode": "226001"},
    )
    assert re_set.status_code == 200
    assert re_set.json()["pincode"] == "226001"

    cleared_null = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"pincode": None},
    )
    assert cleared_null.status_code == 200
    assert cleared_null.json()["pincode"] is None
