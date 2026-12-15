import uuid
from collections.abc import AsyncIterator

import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.database import async_session_factory
from tests.orders_flow import api, store


@pytest.fixture
async def db() -> AsyncIterator[AsyncSession]:
    async with async_session_factory() as session:
        yield session


async def new_store() -> uuid.UUID:
    async with api() as client:
        id_, _ = await store(client)
    return uuid.UUID(id_)


@pytest.fixture
async def store_id() -> uuid.UUID:
    return await new_store()


@pytest.fixture
def wrapping_key(monkeypatch: pytest.MonkeyPatch) -> None:
    import base64

    from pydantic import SecretStr

    from src.shared.config import get_settings

    monkeypatch.setattr(get_settings(), "WHATSAPP_KEK_CURRENT", "test")
    monkeypatch.setattr(
        get_settings(),
        "WHATSAPP_KEK_KEYS",
        {"test": SecretStr(base64.b64encode(b"k" * 32).decode())},
    )


async def connect(
    db: AsyncSession,
    store: uuid.UUID,
    number: str,
    token: str = "test-access-token",
    waba: str = "waba",
) -> uuid.UUID:
    from datetime import timedelta

    from src.bot.onboarding.credentials import seal
    from src.bot.onboarding.models import StoreWhatsAppConnection
    from src.shared.models import utc_now

    secret = seal(store, token)
    db.add(secret)
    await db.flush()
    c = StoreWhatsAppConnection(
        store_id=store,
        meta_phone_number_id=number,
        meta_waba_id=waba,
        display_phone_number="+911234567890",
        credential_ref=secret.id,
        status="active",
        provisioning_step="ready",
        activated_at=utc_now(),
        provisioning_deadline=utc_now() + timedelta(days=1),
    )
    db.add(c)
    await db.commit()
    return c.id


@pytest.fixture
def signup_config(monkeypatch: pytest.MonkeyPatch) -> None:
    """Supply valid local credentials for tests that start the bot."""
    import base64
    import json

    monkeypatch.setenv("META_APP_ID", "app")
    monkeypatch.setenv("META_ES_CONFIG_ID", "config")
    monkeypatch.setenv("WHATSAPP_KEK_CURRENT", "test")
    monkeypatch.setenv(
        "WHATSAPP_KEK_KEYS", json.dumps({"test": base64.b64encode(b"k" * 32).decode()})
    )
