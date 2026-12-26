import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select

from src.admin.__main__ import main
from src.admin.commands import AdminCommandError, seed_demo_store
from src.catalog.models import Product
from src.main import app
from src.shared.config import Settings
from src.shared.database import async_session_factory


async def _sign_in(uid: str, phone: str) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer fake-token:{uid}:{phone}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Play Reviewer"},
        )
        assert response.status_code in (200, 201), response.text


@pytest.mark.asyncio
async def test_seed_demo_works_with_http_seeding_disabled() -> None:
    uid = "admin-cli-reviewer"
    await _sign_in(uid, "+919876540111")
    settings = Settings(ENVIRONMENT="test")  # seeding off, empty allow-list
    assert settings.DEMO_STORE_SEEDING_ENABLED is False

    async with async_session_factory() as db:
        first = await seed_demo_store(db, uid, settings)
    async with async_session_factory() as db:
        again = await seed_demo_store(db, uid, settings)
        products = await db.scalar(
            select(func.count()).select_from(Product).where(Product.store_id == first.store_id)
        )

    assert first.action == "created"
    assert first.products_count == products == 38
    assert again.action == "existing"
    assert again.store_id == first.store_id
    # The command scopes seeding to its own copy; the caller's settings stay off.
    assert settings.DEMO_STORE_SEEDING_ENABLED is False
    assert settings.DEMO_STORE_ALLOWED_FIREBASE_UIDS == []


@pytest.mark.asyncio
async def test_seed_demo_refuses_a_user_who_never_signed_in() -> None:
    async with async_session_factory() as db:
        with pytest.raises(AdminCommandError, match="Sign in once from the app first"):
            await seed_demo_store(db, "never-signed-in", Settings(ENVIRONMENT="test"))


def test_cli_requires_a_uid(capsys: pytest.CaptureFixture[str]) -> None:
    with pytest.raises(SystemExit) as exit_info:
        main(["seed-demo"])
    assert exit_info.value.code == 2
    assert "firebase_uid" in capsys.readouterr().err
