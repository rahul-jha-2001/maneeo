import uuid
from datetime import datetime

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from src.shared.database import async_session_factory
from src.sync.models import StoreSyncState
from src.visual.embedder import EMBEDDING_DIM, MODEL_ID
from tests.conftest import bootstrap_test_store

MANIFEST_KEYS = {
    "store_id",
    "catalog_revision",
    "stock_revision",
    "embedding_revision",
    "embedding_model",
    "generated_at",
}


async def set_revisions(
    store_id: str,
    *,
    catalog: int,
    stock: int,
    embedding: int,
) -> None:
    """Write explicit dataset revisions for ``store_id``.

    The manifest endpoint only reads ``store_sync_states``; these tests set the
    counters directly so they do not depend on domain mutation hooks.
    """
    async with async_session_factory() as session:
        state = await session.get(StoreSyncState, uuid.UUID(store_id))
        if state is None:
            state = StoreSyncState(store_id=uuid.UUID(store_id))
            session.add(state)
        state.catalog_revision = catalog
        state.stock_revision = stock
        state.embedding_revision = embedding
        await session.commit()


async def register_cashier(
    client: AsyncClient,
    *,
    owner_headers: dict[str, str],
    uid: str,
    phone: str,
) -> dict[str, str]:
    """Create a non-owner cashier membership and return its store headers."""
    token = f"fake-token:{uid}:{phone}"
    auth = {"Authorization": f"Bearer {token}"}
    await client.post(
        "/api/v1/auth/bootstrap",
        headers={**auth, "Idempotency-Key": str(uuid.uuid4())},
        json={"display_name": "Cashier User"},
    )
    join_code = (
        await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
    ).json()["join_code"]
    request = await client.post(
        "/api/v1/store-access-requests",
        headers={**auth, "Idempotency-Key": str(uuid.uuid4())},
        json={"join_code": join_code},
    )
    await client.post(
        f"/api/v1/stores/current/access-requests/{request.json()['id']}/approve",
        headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"role_codes": ["cashier"]},
    )
    return {**auth, "X-Store-ID": owner_headers["X-Store-ID"]}


@pytest.mark.asyncio
async def test_manifest_exposes_exact_contract_shape() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="manifest-owner",
            phone="+919800000001",
            store_name="Manifest Store",
        )

        res = await client.get("/api/v1/sync/manifest", headers=headers)

        assert res.status_code == 200, res.text
        body = res.json()
        assert set(body.keys()) == MANIFEST_KEYS
        assert body["store_id"] == store_id
        # A brand new store has no state row yet, so the manifest creates one at 1.
        assert body["catalog_revision"] == 1
        assert body["stock_revision"] == 1
        assert body["embedding_revision"] == 1
        assert set(body["embedding_model"].keys()) == {"id", "dimension", "encoding"}
        assert body["embedding_model"] == {
            "id": MODEL_ID,
            "dimension": EMBEDDING_DIM,
            "encoding": "float32_le_base64",
        }
        generated_at = datetime.fromisoformat(body["generated_at"].replace("Z", "+00:00"))
        assert generated_at.tzinfo is not None


@pytest.mark.asyncio
async def test_manifest_creates_missing_state_row_defensively() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="manifest-defensive-owner",
            phone="+919800000002",
            store_name="Defensive Store",
        )

        # No row exists until the manifest is first read.
        async with async_session_factory() as session:
            assert await session.get(StoreSyncState, uuid.UUID(store_id)) is None

        res = await client.get("/api/v1/sync/manifest", headers=headers)
        assert res.status_code == 200, res.text

        async with async_session_factory() as session:
            state = await session.get(StoreSyncState, uuid.UUID(store_id))
            assert state is not None
            assert state.catalog_revision == 1
            assert state.stock_revision == 1
            assert state.embedding_revision == 1


@pytest.mark.asyncio
async def test_manifest_reflects_current_store_revisions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="manifest-revisions-owner",
            phone="+919800000003",
            store_name="Revision Store",
        )
        await set_revisions(store_id, catalog=42, stock=193, embedding=7)

        res = await client.get("/api/v1/sync/manifest", headers=headers)

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["catalog_revision"] == 42
        assert body["stock_revision"] == 193
        assert body["embedding_revision"] == 7


@pytest.mark.asyncio
async def test_manifest_is_store_isolated() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_a_id, headers_a = await bootstrap_test_store(
            client=client,
            uid="manifest-iso-owner-a",
            phone="+919800000004",
            store_name="Isolation Store A",
        )
        _, store_b_id, headers_b = await bootstrap_test_store(
            client=client,
            uid="manifest-iso-owner-b",
            phone="+919800000005",
            store_name="Isolation Store B",
        )
        await set_revisions(store_a_id, catalog=11, stock=12, embedding=13)
        await set_revisions(store_b_id, catalog=21, stock=22, embedding=23)

        res_a = await client.get("/api/v1/sync/manifest", headers=headers_a)
        res_b = await client.get("/api/v1/sync/manifest", headers=headers_b)

        assert res_a.json()["store_id"] == store_a_id
        assert res_a.json()["catalog_revision"] == 11
        assert res_a.json()["stock_revision"] == 12
        assert res_a.json()["embedding_revision"] == 13
        assert res_b.json()["store_id"] == store_b_id
        assert res_b.json()["catalog_revision"] == 21
        assert res_b.json()["stock_revision"] == 22
        assert res_b.json()["embedding_revision"] == 23


@pytest.mark.asyncio
async def test_manifest_requires_store_context() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, _, _ = await bootstrap_test_store(
            client=client,
            uid="manifest-no-store-owner",
            phone="+919800000006",
            store_name="No Store Header Store",
        )

        res = await client.get(
            "/api/v1/sync/manifest",
            headers={"Authorization": f"Bearer {token}"},
        )

        assert res.status_code == 400
        assert res.json()["error"]["code"] == "invalid_store_context"


@pytest.mark.asyncio
async def test_cashier_can_read_manifest() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="manifest-cashier-owner",
            phone="+919800000007",
            store_name="Cashier Manifest Store",
        )
        await set_revisions(store_id, catalog=5, stock=6, embedding=7)
        cashier_headers = await register_cashier(
            client,
            owner_headers=owner_headers,
            uid="manifest-cashier-uid",
            phone="+919800000008",
        )

        res = await client.get("/api/v1/sync/manifest", headers=cashier_headers)

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["store_id"] == store_id
        assert body["catalog_revision"] == 5
        assert body["stock_revision"] == 6
        assert body["embedding_revision"] == 7
