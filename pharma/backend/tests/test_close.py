import uuid

from httpx import AsyncClient

from tests.test_publish import _setup_publishable_premises


async def test_close_requires_matching_slug(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876610001", slug="close-check"
    )
    pid = premises["id"]

    bad = await client.post(
        f"/api/premises/{pid}/close",
        headers=headers,
        json={"confirm_slug": "wrong-slug"},
    )
    assert bad.status_code == 422

    still_open = await client.get(f"/api/premises/{pid}", headers=headers)
    assert still_open.status_code == 200


async def test_closed_is_404_private_410_public(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876610002", slug="closing-shop"
    )
    pid = premises["id"]

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201
    assert (await client.get("/api/public/p/closing-shop")).status_code == 200

    closed = await client.post(
        f"/api/premises/{pid}/close",
        headers=headers,
        json={"confirm_slug": "closing-shop"},
    )
    assert closed.status_code == 200
    assert closed.json()["closed_at"] is not None

    priv = await client.get(f"/api/premises/{pid}", headers=headers)
    assert priv.status_code == 404
    assert priv.json()["error"]["code"] == "premises_not_found"

    pub_after = await client.get("/api/public/p/closing-shop")
    assert pub_after.status_code == 410
    assert pub_after.json()["error"]["code"] == "page_unavailable"
