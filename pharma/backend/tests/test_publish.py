import uuid
from pathlib import Path

import pytest
from httpx import AsyncClient

from src.publishing import snapshot as snapshot_mod
from tests.conftest import auth_headers, create_premises

FIXTURES = Path(__file__).parent / "fixtures"


async def _setup_publishable_premises(
    client: AsyncClient,
    phone: str,
    *,
    slug: str | None = None,
    pharmacy_type: str = "retail",
    owner_name: str = "Rajesh Sharma",
) -> tuple[dict[str, str], dict[str, str], str]:
    headers = await auth_headers(client, phone)
    overrides: dict[str, str] = {"pharmacy_type": pharmacy_type, "owner_name": owner_name}
    if slug is not None:
        overrides["slug"] = slug
    premises = await create_premises(client, headers, **overrides)
    pid = premises["id"]

    # Licence
    lic = await client.post(
        f"/api/premises/{pid}/licences",
        headers=headers,
        json={
            "licence_type": "form_20",
            "number": "RLF20UP2026999",
            "holder_name": "Ramesh Sharma",
            "valid_until": "2028-12-31",
        },
    )
    assert lic.status_code == 201

    # Photo + Pharmacist with consent
    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "pharmacist_photo"},
        files={"file": ("photo.png", (FIXTURES / "sample.png").read_bytes(), "image/png")},
    )
    assert up.status_code == 201
    photo_id = up.json()["id"]

    pharm = await client.post(
        f"/api/premises/{pid}/pharmacists",
        headers=headers,
        json={
            "name": "Anita Singh",
            "registration_number": "UPPC-777",
            "photo_file_id": photo_id,
            "publish_consent": True,
        },
    )
    assert pharm.status_code == 201

    # Medicine + opening stock + confirm
    med_payload: dict[str, object] = {
        "brand_name": "Dolo 650",
        "generic_name": "Paracetamol",
        "manufacturer": "Micro Labs",
        "mrp_paise": 3000,
        "sale_price_paise": 2800,
        "ptr_paise": 2100,
        "ptc_paise": 2800,
        "purchase_cost_paise": 1800,
    }
    med = await client.post(f"/api/premises/{pid}/medicines", headers=headers, json=med_payload)
    assert med.status_code == 201
    mid = med.json()["id"]

    mv = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 40},
    )
    assert mv.status_code == 201

    conf = await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    assert conf.status_code == 200

    return headers, premises, photo_id


async def test_publish_blocked_records_last_publish_error(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876580001")
    premises = await create_premises(client, headers, slug="blocked-shop")
    pid = premises["id"]

    r = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "publish_blocked"

    p = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert p["last_publish_error"] is not None
    assert "licence_present" in p["last_publish_error"]


async def test_publish_then_public_page(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580002", slug="sharma-pub"
    )
    pid = premises["id"]

    prev = await client.get(f"/api/premises/{pid}/publication/preview", headers=headers)
    assert prev.status_code == 200
    assert prev.json()["rule_id"] == "in-up-retail-v1"

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201
    assert pub.json()["sequence"] == 1

    page = await client.get("/api/public/p/sharma-pub")
    assert page.status_code == 200
    body = page.json()
    assert body["slug"] == "sharma-pub"
    assert body["is_stale"] is False
    assert body["snapshot"]["stock"][0]["brand_name"] == "Dolo 650"
    assert body["snapshot"]["stock"][0]["quantity"] == 40
    assert "purchase_cost" not in body["snapshot"]["stock"][0]
    assert "ptr" not in body["snapshot"]["stock"][0]


async def test_same_idempotency_key_one_publication(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580003", slug="idem-pub"
    )
    pid = premises["id"]
    key = str(uuid.uuid4())

    r1 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": key},
    )
    r2 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": key},
    )
    assert r1.status_code == 201
    assert r2.status_code == 201
    assert r1.json()["id"] == r2.json()["id"]

    pubs = (await client.get(f"/api/premises/{pid}/publications", headers=headers)).json()
    assert pubs["total"] == 1


async def test_failure_mid_publish_keeps_previous(
    client: AsyncClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580004", slug="rollback-pub"
    )
    pid = premises["id"]

    p1 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert p1.status_code == 201
    assert p1.json()["sequence"] == 1

    def boom(*args: object, **kwargs: object) -> dict[str, object]:
        raise RuntimeError("forced failure mid-publish")

    monkeypatch.setattr(snapshot_mod, "build", boom)
    with pytest.raises(RuntimeError):
        await client.post(
            f"/api/premises/{pid}/publication",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )

    # Previous publication still served publicly
    page = await client.get("/api/public/p/rollback-pub")
    assert page.status_code == 200
    assert page.json()["published_at"] == p1.json()["published_at"]

    p = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert p["last_publish_error"] == "internal_error"


async def test_republish_does_not_move_stock_verified_at(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580005", slug="repub-fresh"
    )
    pid = premises["id"]

    before = (await client.get(f"/api/premises/{pid}", headers=headers)).json()["stock_verified_at"]
    assert before is not None

    p1 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert p1.status_code == 201

    p2 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert p2.status_code == 201
    assert p2.json()["sequence"] == 2

    after = (await client.get(f"/api/premises/{pid}", headers=headers)).json()["stock_verified_at"]
    assert after == before


async def test_staff_cannot_publish_403(client: AsyncClient) -> None:
    owner_headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580006", slug="staff-no-pub"
    )
    pid = premises["id"]

    await client.post(
        f"/api/premises/{pid}/members",
        headers=owner_headers,
        json={"phone": "+919876580099", "role": "staff"},
    )
    staff_headers = await auth_headers(client, "+919876580099")

    r = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**staff_headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "owner_only"


async def test_slug_change_after_publish_keeps_old_slug_working(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580007", slug="old-published-slug"
    )
    pid = premises["id"]

    p1 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert p1.status_code == 201

    r = await client.patch(
        f"/api/premises/{pid}",
        headers=headers,
        json={"slug": "new-published-slug"},
    )
    assert r.status_code == 200, r.text
    assert r.json()["slug"] == "new-published-slug"

    old_page = await client.get("/api/public/p/old-published-slug")
    assert old_page.status_code == 200
    assert old_page.json()["slug"] == "new-published-slug"


async def test_published_snapshot_does_not_contain_owner_name(client: AsyncClient) -> None:
    secret_owner = "Private Proprietor Xyzzy"
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876580008", slug="private-owner-shop", owner_name=secret_owner
    )
    pid = premises["id"]

    priv = await client.get(f"/api/premises/{pid}", headers=headers)
    assert priv.status_code == 200
    assert priv.json()["owner_name"] == secret_owner

    prev = await client.get(f"/api/premises/{pid}/publication/preview", headers=headers)
    assert prev.status_code == 200
    assert "owner_name" not in prev.json()["snapshot"]["premises"]
    assert secret_owner not in prev.text

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201
    assert secret_owner not in pub.text

    page = await client.get("/api/public/p/private-owner-shop")
    assert page.status_code == 200
    assert "owner_name" not in page.json()["snapshot"]["premises"]
    assert secret_owner not in page.text

    exports = await client.get(f"/api/premises/{pid}/export/publications.json", headers=headers)
    assert exports.status_code == 200
    assert "owner_name" not in exports.json()[0]["snapshot"]["premises"]
    assert secret_owner not in exports.text
