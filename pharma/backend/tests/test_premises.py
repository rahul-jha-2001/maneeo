import re
import uuid
from collections.abc import Iterator
from pathlib import Path

import pytest
from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.models import AuditEvent
from src.premises import links as premises_links_mod
from src.premises import router as premises_router_mod
from src.premises.models import PremisesSlugAlias
from src.premises.slugs import SLUG_RE, make_slug, new_slug
from tests.conftest import auth_headers, create_premises, rename_published

FIXTURES = Path(__file__).parent / "fixtures"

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


async def _publish_premises(client: AsyncClient, headers: dict[str, str], pid: str) -> None:
    lic = await client.post(
        f"/api/premises/{pid}/licences",
        headers=headers,
        json={
            "licence_type": "form_20",
            "number": f"RLF20UP{uuid.uuid4().hex[:6]}",
            "holder_name": "Ramesh Sharma",
            "valid_until": "2028-12-31",
        },
    )
    assert lic.status_code == 201, lic.text

    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "pharmacist_photo"},
        files={"file": ("photo.png", (FIXTURES / "sample.png").read_bytes(), "image/png")},
    )
    assert up.status_code == 201, up.text
    photo_id = up.json()["id"]

    pharm = await client.post(
        f"/api/premises/{pid}/pharmacists",
        headers=headers,
        json={
            "name": "Anita Singh",
            "registration_number": f"UPPC-{uuid.uuid4().hex[:4]}",
            "photo_file_id": photo_id,
            "publish_consent": True,
        },
    )
    assert pharm.status_code == 201, pharm.text

    med = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": "Dolo 650", "mrp_paise": 3000, "sale_price_paise": 2800},
    )
    assert med.status_code == 201, med.text
    mv = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": med.json()["id"], "kind": "opening", "quantity": 10},
    )
    assert mv.status_code == 201, mv.text
    assert (
        await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    ).status_code == 200
    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201, pub.text


async def _alias_slugs(db: AsyncSession, pid: str) -> set[str]:
    rows = await db.execute(
        select(PremisesSlugAlias.slug).where(PremisesSlugAlias.premises_id == uuid.UUID(pid))
    )
    return set(rows.scalars().all())


async def test_rename_keeps_code_suffix(client: AsyncClient, db: AsyncSession) -> None:
    headers = await auth_headers(client, "+919876543240")
    shop = await create_premises(
        client, headers, name="Rahul Jha Pharmacy", slug="rahul-jha-pharmacy-k7m2qp"
    )
    r = await client.patch(
        f"/api/premises/{shop['id']}", headers=headers, json={"name": "Sharma Medical Store"}
    )
    assert r.status_code == 200, r.text
    assert r.json()["slug"] == "sharma-medical-store-k7m2qp"

    # Audit event records before and after slug.
    events = (
        (
            await db.execute(
                select(AuditEvent).where(
                    AuditEvent.premises_id == uuid.UUID(shop["id"]),
                    AuditEvent.action == "premises.updated",
                )
            )
        )
        .scalars()
        .all()
    )
    assert len(events) == 1
    assert events[0].before is not None and events[0].before["slug"] == "rahul-jha-pharmacy-k7m2qp"
    assert events[0].after is not None and events[0].after["slug"] == "sharma-medical-store-k7m2qp"


async def test_rename_case_and_punctuation_only_keeps_slug(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543241")
    shop = await create_premises(
        client, headers, name="Sharma Medical Store", slug="sharma-medical-store-k7m2qp"
    )
    r = await client.patch(
        f"/api/premises/{shop['id']}", headers=headers, json={"name": "sharma medical store!"}
    )
    assert r.status_code == 200, r.text
    assert r.json()["slug"] == "sharma-medical-store-k7m2qp"


@pytest.mark.parametrize("custom_slug", ["old-custom-slug", "my-shop-123456"])
async def test_rename_custom_slug_without_code_gets_fresh_code(
    client: AsyncClient, custom_slug: str
) -> None:
    headers = await auth_headers(client, f"+9198765432{42 if 'old' in custom_slug else 43}")
    shop = await create_premises(client, headers, name="Old Shop", slug=custom_slug)
    r = await client.patch(
        f"/api/premises/{shop['id']}", headers=headers, json={"name": "Sharma Medical Store"}
    )
    assert r.status_code == 200, r.text
    assert re.fullmatch(rf"sharma-medical-store-{CODE}", r.json()["slug"])


async def test_rename_published_premises_stores_old_slug_alias(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876543244")
    shop = await create_premises(
        client, headers, name="Rahul Jha Pharmacy", slug="rahul-jha-pharmacy-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, headers, pid)

    r = await rename_published(client, headers, pid, "Sharma Medical Store")
    assert r.status_code == 200, r.text
    assert r.json()["slug"] == "sharma-medical-store-k7m2qp"
    assert await _alias_slugs(db, pid) == {"rahul-jha-pharmacy-k7m2qp"}


async def test_rename_previously_published_then_unpublished_stores_alias(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876543245")
    shop = await create_premises(
        client, headers, name="First Name Shop", slug="first-name-shop-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, headers, pid)
    assert (
        await client.delete(f"/api/premises/{pid}/publication", headers=headers)
    ).status_code == 204

    r = await rename_published(client, headers, pid, "Second Name Shop")
    assert r.status_code == 200, r.text
    assert r.json()["slug"] == "second-name-shop-k7m2qp"
    assert await _alias_slugs(db, pid) == {"first-name-shop-k7m2qp"}


async def test_rename_unpublished_premises_stores_no_alias(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876543246")
    shop = await create_premises(
        client, headers, name="Rahul Jha Pharmacy", slug="rahul-jha-pharmacy-k7m2qp"
    )
    pid = shop["id"]

    r = await client.patch(
        f"/api/premises/{pid}", headers=headers, json={"name": "Sharma Medical Store"}
    )
    assert r.status_code == 200, r.text
    assert r.json()["slug"] == "sharma-medical-store-k7m2qp"
    assert await _alias_slugs(db, pid) == set()


async def test_rename_back_reuses_old_slug_and_removes_alias(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876543247")
    shop = await create_premises(
        client, headers, name="Rahul Jha Pharmacy", slug="rahul-jha-pharmacy-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, headers, pid)

    r1 = await rename_published(client, headers, pid, "Sharma Medical Store")
    assert r1.status_code == 200
    assert r1.json()["slug"] == "sharma-medical-store-k7m2qp"
    assert await _alias_slugs(db, pid) == {"rahul-jha-pharmacy-k7m2qp"}

    r2 = await rename_published(client, headers, pid, "Rahul Jha Pharmacy")
    assert r2.status_code == 200
    assert r2.json()["slug"] == "rahul-jha-pharmacy-k7m2qp"
    # Old alias is removed (now current), and the intermediate slug becomes an alias.
    assert await _alias_slugs(db, pid) == {"sharma-medical-store-k7m2qp"}
    assert "rahul-jha-pharmacy-k7m2qp" not in await _alias_slugs(db, pid)


async def test_cannot_take_another_premises_alias(
    client: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    headers = await auth_headers(client, "+919876543248")
    shop_a = await create_premises(
        client, headers, name="Alpha Pharmacy", slug="alpha-pharmacy-k7m2qp"
    )
    await _publish_premises(client, headers, shop_a["id"])
    r_rename = await rename_published(client, headers, shop_a["id"], "Beta Pharmacy")
    assert r_rename.status_code == 200
    assert await _alias_slugs(db, shop_a["id"]) == {"alpha-pharmacy-k7m2qp"}

    # New premises with manual slug matching shop_a's alias -> 409
    r_create_manual = await client.post(
        "/api/premises",
        headers=headers,
        json={
            "name": "Copycat",
            "owner_name": "Someone",
            "slug": "alpha-pharmacy-k7m2qp",
            "jurisdiction": "IN-UP",
            "pharmacy_type": "retail",
        },
    )
    assert r_create_manual.status_code == 409
    assert r_create_manual.json()["error"]["code"] == "slug_taken"

    # Manual PATCH slug matching shop_a's alias -> 409
    shop_b = await create_premises(
        client, headers, name="Gamma Pharmacy", slug="gamma-pharmacy-r8n3ws"
    )
    r_patch_manual = await client.patch(
        f"/api/premises/{shop_b['id']}",
        headers=headers,
        json={"slug": "alpha-pharmacy-k7m2qp"},
    )
    assert r_patch_manual.status_code == 409
    assert r_patch_manual.json()["error"]["code"] == "slug_taken"

    # Auto slug on create hitting alias -> retries and picks another slug
    picks = _codes("alpha-pharmacy-k7m2qp", "alpha-pharmacy-z9y8x7")
    monkeypatch.setattr(premises_router_mod, "new_slug", lambda _name: next(picks))
    shop_c = await create_premises(client, headers, name="Alpha Pharmacy")
    assert shop_c["slug"] == "alpha-pharmacy-z9y8x7"

    # Rename hitting another shop's alias -> falls back to new_slug with retries
    shop_d = await create_premises(
        client, headers, name="Delta Pharmacy", slug="delta-pharmacy-k7m2qp"
    )
    picks2 = _codes("alpha-pharmacy-k7m2qp", "alpha-pharmacy-w6v5u4")
    monkeypatch.setattr(premises_links_mod, "new_slug", lambda _name: next(picks2))
    r_rename_d = await client.patch(
        f"/api/premises/{shop_d['id']}", headers=headers, json={"name": "Alpha Pharmacy"}
    )
    assert r_rename_d.status_code == 200
    assert r_rename_d.json()["slug"] == "alpha-pharmacy-w6v5u4"


async def test_staff_rename_moves_link_but_manual_slug_is_owner_only(
    client: AsyncClient, db: AsyncSession
) -> None:
    owner_headers = await auth_headers(client, "+919876543250")
    shop = await create_premises(client, owner_headers, name="Owner Shop", slug="owner-shop-k7m2qp")
    pid = shop["id"]
    await _publish_premises(client, owner_headers, pid)

    inv = await client.post(
        f"/api/premises/{pid}/members",
        headers=owner_headers,
        json={"phone": "+919876543251", "role": "staff"},
    )
    assert inv.status_code == 201, inv.text
    staff_headers = await auth_headers(client, "+919876543251")

    r_manual = await client.patch(
        f"/api/premises/{pid}", headers=staff_headers, json={"slug": "custom-staff-slug"}
    )
    assert r_manual.status_code == 403
    assert r_manual.json()["error"]["code"] == "owner_only"

    r_rename = await rename_published(
        client, staff_headers, pid, "Staff Renamed Shop", publisher=owner_headers
    )
    assert r_rename.status_code == 200, r_rename.text
    assert r_rename.json()["slug"] == "staff-renamed-shop-k7m2qp"
    assert await _alias_slugs(db, pid) == {"owner-shop-k7m2qp"}


async def test_rename_published_premises_sets_link_notice_pending(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543260")
    shop = await create_premises(
        client, headers, name="Original Pharmacy", slug="original-pharmacy-k7m2qp"
    )
    assert shop["link_changed_at"] is None
    assert shop["link_notice_dismissed_at"] is None
    assert shop["link_notice_pending"] is False

    pid = shop["id"]
    await _publish_premises(client, headers, pid)

    r = await rename_published(client, headers, pid, "Renamed Pharmacy")
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["link_changed_at"] is not None
    assert body["link_notice_dismissed_at"] is None
    assert body["link_notice_pending"] is True

    fetched = await client.get(f"/api/premises/{pid}", headers=headers)
    assert fetched.status_code == 200
    assert fetched.json()["link_notice_pending"] is True
    assert fetched.json()["link_changed_at"] == body["link_changed_at"]


async def test_rename_unpublished_premises_leaves_link_notice_false(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543261")
    shop = await create_premises(
        client, headers, name="Draft Pharmacy", slug="draft-pharmacy-k7m2qp"
    )
    pid = shop["id"]

    r = await client.patch(
        f"/api/premises/{pid}", headers=headers, json={"name": "New Draft Pharmacy"}
    )
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["link_changed_at"] is None
    assert body["link_notice_dismissed_at"] is None
    assert body["link_notice_pending"] is False


async def test_dismiss_link_notice_and_later_rename(client: AsyncClient, db: AsyncSession) -> None:
    headers = await auth_headers(client, "+919876543262")
    shop = await create_premises(
        client, headers, name="First Pharmacy", slug="first-pharmacy-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, headers, pid)

    renamed = await rename_published(client, headers, pid, "Second Pharmacy")
    assert renamed.status_code == 200
    assert renamed.json()["link_notice_pending"] is True
    first_changed_at = renamed.json()["link_changed_at"]

    dismissed = await client.post(f"/api/premises/{pid}/link-notice/dismiss", headers=headers)
    assert dismissed.status_code == 200, dismissed.text
    d_body = dismissed.json()
    assert d_body["link_changed_at"] == first_changed_at
    assert d_body["link_notice_dismissed_at"] is not None
    assert d_body["link_notice_pending"] is False

    # Idempotent: calling again succeeds and keeps link_notice_pending False.
    dismissed_again = await client.post(f"/api/premises/{pid}/link-notice/dismiss", headers=headers)
    assert dismissed_again.status_code == 200, dismissed_again.text
    assert dismissed_again.json()["link_notice_pending"] is False
    assert dismissed_again.json()["link_notice_dismissed_at"] is not None

    # A later rename sets link_changed_at past dismissed_at, making it pending again.
    renamed_again = await rename_published(client, headers, pid, "Third Pharmacy")
    assert renamed_again.status_code == 200
    assert renamed_again.json()["link_notice_pending"] is True
    assert renamed_again.json()["link_changed_at"] != first_changed_at

    # Dismiss writes audit events.
    events = (
        (
            await db.execute(
                select(AuditEvent)
                .where(
                    AuditEvent.premises_id == uuid.UUID(pid),
                    AuditEvent.action == "premises.link_notice_dismissed",
                )
                .order_by(AuditEvent.at.asc())
            )
        )
        .scalars()
        .all()
    )
    assert len(events) == 2
    assert events[0].entity_type == "premises"
    assert events[0].entity_id == uuid.UUID(pid)
    assert events[0].before is not None and events[0].before["link_notice_dismissed_at"] is None
    assert events[0].after is not None and events[0].after["link_notice_dismissed_at"] is not None


async def test_dismiss_link_notice_staff_allowed_non_member_denied(client: AsyncClient) -> None:
    owner_headers = await auth_headers(client, "+919876543263")
    outsider_headers = await auth_headers(client, "+919876543265")

    shop = await create_premises(
        client, owner_headers, name="Shared Pharmacy", slug="shared-pharmacy-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, owner_headers, pid)

    inv = await client.post(
        f"/api/premises/{pid}/members",
        headers=owner_headers,
        json={"phone": "+919876543264", "role": "staff"},
    )
    assert inv.status_code == 201, inv.text
    # Activate staff invite by signing in.
    staff_headers = await auth_headers(client, "+919876543264")

    renamed = await rename_published(client, owner_headers, pid, "Shared Renamed")
    assert renamed.status_code == 200
    assert renamed.json()["link_notice_pending"] is True

    outsider_r = await client.post(
        f"/api/premises/{pid}/link-notice/dismiss", headers=outsider_headers
    )
    assert outsider_r.status_code in (403, 404)

    staff_r = await client.post(f"/api/premises/{pid}/link-notice/dismiss", headers=staff_headers)
    assert staff_r.status_code == 200, staff_r.text
    assert staff_r.json()["link_notice_pending"] is False
    assert staff_r.json()["link_notice_dismissed_at"] is not None


async def test_published_rename_keeps_link_until_publish(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876543270")
    shop = await create_premises(
        client, headers, name="Old Name Pharmacy", slug="old-name-pharmacy-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, headers, pid)

    saved = await client.patch(
        f"/api/premises/{pid}", headers=headers, json={"name": "New Name Pharmacy"}
    )
    assert saved.status_code == 200, saved.text
    assert saved.json()["name"] == "New Name Pharmacy"
    assert saved.json()["slug"] == "old-name-pharmacy-k7m2qp"
    assert saved.json()["link_notice_pending"] is False
    assert await _alias_slugs(db, pid) == set()
    assert saved.json()["name_publish_pending"] is True

    # The link and the page it opens still agree: old link, old name.
    page = await client.get("/api/public/p/old-name-pharmacy-k7m2qp")
    assert page.status_code == 200
    assert page.json()["snapshot"]["premises"]["name"] == "Old Name Pharmacy"
    assert (await client.get("/api/public/p/new-name-pharmacy-k7m2qp")).status_code == 404

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201, pub.text

    after = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert after["slug"] == "new-name-pharmacy-k7m2qp"
    assert after["link_notice_pending"] is True
    assert after["name_publish_pending"] is False
    assert await _alias_slugs(db, pid) == {"old-name-pharmacy-k7m2qp"}
    for slug in ("new-name-pharmacy-k7m2qp", "old-name-pharmacy-k7m2qp"):
        page = await client.get(f"/api/public/p/{slug}")
        assert page.status_code == 200, slug
        assert page.json()["slug"] == "new-name-pharmacy-k7m2qp"
        assert page.json()["snapshot"]["premises"]["name"] == "New Name Pharmacy"


async def test_rename_and_back_before_publish_leaves_link_alone(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876543271")
    shop = await create_premises(
        client, headers, name="Steady Pharmacy", slug="steady-pharmacy-k7m2qp"
    )
    pid = shop["id"]
    await _publish_premises(client, headers, pid)

    for name in ("Wobbly Pharmacy", "Steady Pharmacy"):
        r = await client.patch(f"/api/premises/{pid}", headers=headers, json={"name": name})
        assert r.status_code == 200, r.text
    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201, pub.text

    after = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert after["slug"] == "steady-pharmacy-k7m2qp"
    assert after["link_notice_pending"] is False
    assert await _alias_slugs(db, pid) == set()


async def test_name_publish_pending_only_after_a_publish(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876543272")
    shop = await create_premises(client, headers, name="Draft Store", slug="draft-store-k7m2qp")
    assert shop["name_publish_pending"] is False
    r = await client.patch(
        f"/api/premises/{shop['id']}", headers=headers, json={"name": "Draft Store Two"}
    )
    assert r.status_code == 200, r.text
    # Never published: there is no live name for the new one to differ from.
    assert r.json()["name_publish_pending"] is False
