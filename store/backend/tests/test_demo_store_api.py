import uuid
from collections.abc import Iterator
from datetime import datetime

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select

from src.bot.retail.catalogue import load_revisions
from src.catalog.image_models import ProductImage
from src.catalog.models import Product
from src.demo_store import service as demo_service
from src.demo_store.scenario import build_demo_snapshot, demo_extra_product_ids
from src.imports.schemas import MobileSnapshotImportRequest
from src.inventory.models import InventoryLedgerEntry
from src.main import app
from src.shared.config import Settings, get_settings
from src.shared.database import async_session_factory
from src.stores.models import Store, StoreMembership
from tests.draft_sync_helpers import create_product


async def _bootstrap_user(client: AsyncClient, uid: str, phone: str) -> str:
    token = f"fake-token:{uid}:{phone}"
    response = await client.post(
        "/api/v1/auth/bootstrap",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": str(uuid.uuid4()),
        },
        json={"display_name": "Play Reviewer"},
    )
    assert response.status_code in (200, 201), response.text
    return token


@pytest.mark.asyncio
async def test_seed_endpoint_creates_demo_store_catalog_and_images() -> None:
    uid = "play-reviewer-demo"
    settings = Settings(
        ENVIRONMENT="test",
        DEMO_STORE_SEEDING_ENABLED=True,
        DEMO_STORE_ALLOWED_FIREBASE_UIDS=[uid],
    )
    app.dependency_overrides[get_settings] = lambda: settings
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            token = await _bootstrap_user(client, uid, "+919876540099")
            response = await client.post(
                "/api/v1/demo-store/seed",
                headers={
                    "Authorization": f"Bearer {token}",
                    "Idempotency-Key": str(uuid.uuid4()),
                },
            )
            assert response.status_code == 201, response.text
            payload = response.json()
            assert payload["action"] == "created"
            assert payload["products_count"] == 38
            assert payload["images_count"] == 27
            assert payload["bills_count"] == 5
            store_id = uuid.UUID(payload["store_id"])

            repeated = await client.post(
                "/api/v1/demo-store/seed",
                headers={
                    "Authorization": f"Bearer {token}",
                    "Idempotency-Key": str(uuid.uuid4()),
                },
            )
            assert repeated.status_code == 200, repeated.text
            assert repeated.json()["action"] == "existing"
            assert repeated.json()["store_id"] == str(store_id)

        async with async_session_factory() as db:
            assert (
                await db.scalar(select(func.count(Product.id)).where(Product.store_id == store_id))
                == 38
            )
            assert (
                await db.scalar(
                    select(func.count(ProductImage.id)).where(ProductImage.store_id == store_id)
                )
                == 27
            )
            store = await db.get(Store, store_id)
            assert store is not None
            assert store.name == "Maneeo Demo Shop"
            membership = await db.scalar(
                select(StoreMembership).where(StoreMembership.store_id == store_id)
            )
            assert membership is not None
            assert membership.membership_type == "owner"
    finally:
        app.dependency_overrides.pop(get_settings, None)


@pytest.mark.asyncio
async def test_seed_endpoint_rejects_non_allowlisted_user() -> None:
    settings = Settings(
        ENVIRONMENT="test",
        DEMO_STORE_SEEDING_ENABLED=True,
        DEMO_STORE_ALLOWED_FIREBASE_UIDS=["someone-else"],
    )
    app.dependency_overrides[get_settings] = lambda: settings
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            token = await _bootstrap_user(client, "not-allowed", "+919876540098")
            response = await client.post(
                "/api/v1/demo-store/seed",
                headers={
                    "Authorization": f"Bearer {token}",
                    "Idempotency-Key": str(uuid.uuid4()),
                },
            )
        assert response.status_code == 403
        assert response.json()["error"]["code"] == "demo_store_unavailable"
    finally:
        app.dependency_overrides.pop(get_settings, None)


def _v1_snapshot(
    seed_time: datetime, store_id: uuid.UUID | None = None
) -> MobileSnapshotImportRequest:
    """What the v1 seed created: the fixture products and the bills that only sell them."""
    full = build_demo_snapshot(seed_time, store_id=store_id)
    extras = demo_extra_product_ids(store_id)
    extra_bills = {line.bill_id for line in full.bill_lines if line.product_id in extras}
    sold: dict[uuid.UUID, int] = {}
    for line in full.bill_lines:
        if line.bill_id in extra_bills and line.product_id not in extras:
            sold[line.product_id] = sold.get(line.product_id, 0) + line.base_quantity
    products = [
        p.model_copy(update={"stock_base_quantity": p.stock_base_quantity + sold.get(p.id, 0)})
        for p in full.products
        if p.id not in extras
    ]
    return full.model_copy(
        update={
            "products": products,
            "selling_options": [o for o in full.selling_options if o.product_id not in extras],
            "ledger_entries": [
                e
                for e in full.ledger_entries
                if e.product_id not in extras and e.bill_id not in extra_bills
            ],
            "bills": [b for b in full.bills if b.id not in extra_bills],
            "bill_lines": [line for line in full.bill_lines if line.bill_id not in extra_bills],
        }
    )


@pytest.fixture
def demo_owner() -> Iterator[str]:
    uid = "demo-topup-owner"
    settings = Settings(
        ENVIRONMENT="test",
        DEMO_STORE_SEEDING_ENABLED=True,
        DEMO_STORE_ALLOWED_FIREBASE_UIDS=[uid],
    )
    app.dependency_overrides[get_settings] = lambda: settings
    yield uid
    app.dependency_overrides.pop(get_settings, None)


async def _seed(client: AsyncClient, token: str) -> dict[str, object]:
    response = await client.post(
        "/api/v1/demo-store/seed",
        headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
    )
    assert response.status_code in (200, 201), response.text
    body: dict[str, object] = response.json()
    return body


async def _stock(store_id: uuid.UUID) -> dict[uuid.UUID, int]:
    async with async_session_factory() as db:
        rows = await db.execute(
            select(Product.id, Product.stock_base_quantity).where(Product.store_id == store_id)
        )
        return {row[0]: row[1] for row in rows}


@pytest.mark.asyncio
async def test_seed_tops_up_a_v1_demo_store_once(
    demo_owner: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token = await _bootstrap_user(client, demo_owner, "+919876540097")
        monkeypatch.setattr(demo_service, "build_demo_snapshot", _v1_snapshot)
        first = await _seed(client, token)
        assert first["products_count"] == 32 and first["bills_count"] == 4
        store_id = uuid.UUID(str(first["store_id"]))
        v1_stock = await _stock(store_id)
        async with async_session_factory() as db:
            revisions_before = await load_revisions(db, store_id)

        monkeypatch.undo()
        topped = await _seed(client, token)
        assert topped["action"] == "existing"
        assert topped["products_count"] == 38
        assert topped["bills_count"] == 4  # no new bill on a top-up

        stock = await _stock(store_id)
        assert {pid: q for pid, q in stock.items() if pid in v1_stock} == v1_stock
        full = build_demo_snapshot(datetime.now().astimezone(), store_id=store_id)
        extras = {p.id: p.stock_base_quantity for p in full.products if p.id not in v1_stock}
        assert {pid: q for pid, q in stock.items() if pid in extras} == extras
        async with async_session_factory() as db:
            opening = dict(
                (
                    await db.execute(
                        select(
                            InventoryLedgerEntry.product_id,
                            func.sum(InventoryLedgerEntry.delta_base_quantity),
                        )
                        .where(InventoryLedgerEntry.product_id.in_(list(extras)))
                        .group_by(InventoryLedgerEntry.product_id)
                    )
                ).all()
            )
            assert opening == extras  # one opening entry per new product, equal to its stock
            catalog_rev, stock_rev = await load_revisions(db, store_id)
        assert catalog_rev > revisions_before[0] and stock_rev > revisions_before[1]

        again = await _seed(client, token)
        assert again["products_count"] == 38
        assert again["ledger_entries_count"] == topped["ledger_entries_count"]
        assert await _stock(store_id) == stock


@pytest.mark.asyncio
async def test_seed_still_refuses_a_demo_store_with_other_products(demo_owner: str) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token = await _bootstrap_user(client, demo_owner, "+919876540096")
        store_id = (await _seed(client, token))["store_id"]
        headers = {"Authorization": f"Bearer {token}", "X-Store-ID": str(store_id)}
        await create_product(client, headers, name="Owner's own product")

        response = await client.post(
            "/api/v1/demo-store/seed",
            headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
        )
        assert response.status_code == 409, response.text
        assert response.json()["error"]["code"] == "demo_store_not_empty"
