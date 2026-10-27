import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select

from src.catalog.image_models import ProductImage
from src.catalog.models import Product
from src.main import app
from src.shared.config import Settings, get_settings
from src.shared.database import async_session_factory
from src.stores.models import Store, StoreMembership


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
            assert payload["products_count"] == 32
            assert payload["images_count"] == 27
            assert payload["bills_count"] == 4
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
                == 32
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
