import uuid
from datetime import timedelta

from httpx import AsyncClient
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.premises.models import Premises
from src.publishing.models import Publication
from src.shared.models import utc_now
from tests.test_publish import _setup_publishable_premises


async def test_stale_flag_after_8_days(client: AsyncClient, db: AsyncSession) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590001", slug="stale-shop"
    )
    pid = premises["id"]

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201
    pub_id = uuid.UUID(pub.json()["id"])

    eight_days_ago = utc_now() - timedelta(days=8)
    await db.execute(
        update(Publication).where(Publication.id == pub_id).values(stock_verified_at=eight_days_ago)
    )
    await db.commit()

    page = await client.get("/api/public/p/stale-shop")
    assert page.status_code == 200
    assert page.json()["is_stale"] is True


async def test_suspended_is_410(client: AsyncClient, db: AsyncSession) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590002", slug="suspended-shop"
    )
    pid = premises["id"]

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201

    await db.execute(
        update(Premises)
        .where(Premises.id == uuid.UUID(pid))
        .values(suspended_at=utc_now(), suspended_reason="Inspection hold")
    )
    await db.commit()

    page = await client.get("/api/public/p/suspended-shop")
    assert page.status_code == 410
    assert page.json()["error"]["code"] == "page_unavailable"


async def test_unpublished_is_404(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590003", slug="unpub-shop"
    )
    pid = premises["id"]

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201

    del_r = await client.delete(f"/api/premises/{pid}/publication", headers=headers)
    assert del_r.status_code == 204

    page = await client.get("/api/public/p/unpub-shop")
    assert page.status_code == 404
    assert page.json()["error"]["code"] == "page_not_found"


async def test_old_publication_photo_not_served_after_republish(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590004", slug="repub-photo"
    )
    pid = premises["id"]

    p1 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert p1.status_code == 201
    page1 = (await client.get("/api/public/p/repub-photo")).json()
    old_photo_url = page1["snapshot"]["pharmacists"][0]["photo"]
    assert (await client.get(old_photo_url)).status_code == 200

    p2 = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert p2.status_code == 201
    page2 = (await client.get("/api/public/p/repub-photo")).json()
    new_photo_url = page2["snapshot"]["pharmacists"][0]["photo"]
    assert new_photo_url != old_photo_url
    assert (await client.get(new_photo_url)).status_code == 200
    assert (await client.get(old_photo_url)).status_code == 404


async def test_private_file_not_served_publicly(client: AsyncClient) -> None:
    headers, premises, private_photo_id = await _setup_publishable_premises(
        client, "+919876590005", slug="priv-file"
    )
    pid = premises["id"]
    await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )

    r = await client.get(f"/api/public/files/{private_photo_id}")
    assert r.status_code == 404


async def test_cache_control_header(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590006", slug="cached-shop"
    )
    pid = premises["id"]
    await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )

    page = await client.get("/api/public/p/cached-shop")
    assert page.status_code == 200
    # Phones keep it a minute; nginx keeps it five, so a publish shows within ~6.
    assert page.headers.get("cache-control") == "public, max-age=60, s-maxage=300"


async def test_alias_returns_200_with_current_slug(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590010", slug="original-shop-k7m2qp"
    )
    pid = premises["id"]
    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201

    r1 = await client.patch(
        f"/api/premises/{pid}", headers=headers, json={"name": "Second Name Shop"}
    )
    assert r1.status_code == 200
    assert r1.json()["slug"] == "second-name-shop-k7m2qp"

    r2 = await client.patch(
        f"/api/premises/{pid}", headers=headers, json={"name": "Third Name Shop"}
    )
    assert r2.status_code == 200
    assert r2.json()["slug"] == "third-name-shop-k7m2qp"

    for old_slug in ("original-shop-k7m2qp", "second-name-shop-k7m2qp"):
        page = await client.get(f"/api/public/p/{old_slug}")
        assert page.status_code == 200, old_slug
        assert page.json()["slug"] == "third-name-shop-k7m2qp"


async def test_unknown_slug_is_404(client: AsyncClient) -> None:
    page = await client.get("/api/public/p/does-not-exist-anywhere")
    assert page.status_code == 404
    assert page.json()["error"]["code"] == "page_not_found"


async def test_alias_matches_suspended_and_closed_status(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590011", slug="status-old-k7m2qp"
    )
    pid = premises["id"]
    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201

    r = await client.patch(f"/api/premises/{pid}", headers=headers, json={"name": "Status New"})
    assert r.status_code == 200
    new_slug_val = r.json()["slug"]
    assert new_slug_val != "status-old-k7m2qp"

    # Suspended -> both current and alias return 410
    await db.execute(
        update(Premises)
        .where(Premises.id == uuid.UUID(pid))
        .values(suspended_at=utc_now(), suspended_reason="Hold")
    )
    await db.commit()
    assert (await client.get(f"/api/public/p/{new_slug_val}")).status_code == 410
    assert (await client.get("/api/public/p/status-old-k7m2qp")).status_code == 410

    # Unsuspend, then close -> both return 410
    await db.execute(
        update(Premises)
        .where(Premises.id == uuid.UUID(pid))
        .values(suspended_at=None, suspended_reason=None)
    )
    await db.commit()
    closed = await client.post(
        f"/api/premises/{pid}/close",
        headers=headers,
        json={"confirm_slug": new_slug_val},
    )
    assert closed.status_code == 200
    assert (await client.get(f"/api/public/p/{new_slug_val}")).status_code == 410
    assert (await client.get("/api/public/p/status-old-k7m2qp")).status_code == 410


async def test_alias_of_unpublished_premises_is_404(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876590012", slug="unpub-old-k7m2qp"
    )
    pid = premises["id"]
    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201
    r = await client.patch(f"/api/premises/{pid}", headers=headers, json={"name": "Unpub New"})
    assert r.status_code == 200
    new_slug_val = r.json()["slug"]
    assert new_slug_val != "unpub-old-k7m2qp"

    del_r = await client.delete(f"/api/premises/{pid}/publication", headers=headers)
    assert del_r.status_code == 204
    assert (await client.get(f"/api/public/p/{new_slug_val}")).status_code == 404
    assert (await client.get("/api/public/p/unpub-old-k7m2qp")).status_code == 404
