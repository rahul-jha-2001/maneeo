import os
import uuid
from collections.abc import Iterator
from importlib import import_module
from typing import Any

import pytest
import pytest_asyncio
from httpx import AsyncClient
from sqlalchemy import text

from src.bot.agent import llm_understand
from src.devices import push as push_module
from src.devices.push import PushMessage, SendResult, get_push_sender
from src.identity.firebase import (
    FakeFirebaseTokenVerifier,
    FakeFirebaseUserAdmin,
    get_token_verifier,
    get_user_admin,
)
from src.main import app
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from src.shared.observability.logging import clear_request_context, configure_logging
from src.visual.deps import get_embedder
from tests.db_guard import UnsafeTestDatabaseError, assert_test_database
from tests.migration_helpers import migration_db as migration_db  # noqa: F401

# Must run before any fixture can touch the database.
try:
    assert_test_database(get_settings().DATABASE_URL)
except UnsafeTestDatabaseError as error:
    pytest.exit(str(error), returncode=2)


@pytest.fixture(autouse=True)
def _no_paid_llm(monkeypatch: pytest.MonkeyPatch) -> None:
    """A key in store/backend/.env must not make tests call the real LLM (paid, flaky).

    The bot turns its LLM parser on when a key is configured. Every test sees it as
    unconfigured, both where it is defined and where the bot lifespan imports it,
    unless RUN_LLM_TESTS=1 opts in to the paid tests.
    """
    if os.environ.get("RUN_LLM_TESTS") == "1":
        return
    monkeypatch.setattr(llm_understand, "llm_configured", lambda: False)
    try:
        lifespan = import_module("src.bot.lifespan")
    except ModuleNotFoundError as exc:
        if exc.name != "src.bot.lifespan":
            raise
    else:
        monkeypatch.setattr(lifespan, "llm_configured", lambda: False)


@pytest_asyncio.fixture(autouse=True)
async def clean_database() -> None:
    async with async_session_factory() as session:
        await session.execute(
            text(
                "TRUNCATE TABLE bot_chat_messages, bot_conversations, store_memberships, "
                "idempotency_records, whatsapp_credentials, stores, users, "
                "shared_barcode_catalog_entries, shared_barcode_catalog_sources CASCADE"
            )
        )
        # LangGraph creates these only when configured. Keep its migration history intact.
        await session.execute(
            text("""
                DO $$
                BEGIN
                    IF to_regclass('public.checkpoints') IS NOT NULL THEN
                        TRUNCATE TABLE public.checkpoints;
                    END IF;
                    IF to_regclass('public.checkpoint_blobs') IS NOT NULL THEN
                        TRUNCATE TABLE public.checkpoint_blobs;
                    END IF;
                    IF to_regclass('public.checkpoint_writes') IS NOT NULL THEN
                        TRUNCATE TABLE public.checkpoint_writes;
                    END IF;
                END $$;
            """)
        )
        await session.commit()


@pytest.fixture(autouse=True)
def fake_firebase_verifier() -> Iterator[FakeFirebaseTokenVerifier]:
    fake = FakeFirebaseTokenVerifier()
    app.dependency_overrides[get_token_verifier] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_token_verifier, None)


@pytest.fixture(autouse=True)
def fake_firebase_user_admin() -> Iterator[FakeFirebaseUserAdmin]:
    """Never reach the real Firebase Admin SDK from tests."""
    fake = FakeFirebaseUserAdmin()
    app.dependency_overrides[get_user_admin] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_user_admin, None)


class FakePushSender:
    """Records messages; `rejected` lists tokens reported unregistered, `raises` fails the send."""

    def __init__(self) -> None:
        self.sent: list[PushMessage] = []
        self.rejected: list[str] = []
        self.failed = 0
        self.raises: Exception | None = None

    def send(self, messages: list[PushMessage]) -> SendResult:
        if self.raises is not None:
            raise self.raises
        self.sent.extend(messages)
        return SendResult(rejected=list(self.rejected), failed=self.failed)


@pytest.fixture(autouse=True)
def fake_push_sender() -> Iterator[FakePushSender]:
    """Never reach FCM from tests."""
    fake = FakePushSender()
    app.dependency_overrides[get_push_sender] = lambda: fake
    # Code outside a request (WhatsApp provisioning) calls get_push_sender() directly.
    previous = push_module._default_sender
    push_module._default_sender = fake
    yield fake
    push_module._default_sender = previous
    app.dependency_overrides.pop(get_push_sender, None)


@pytest.fixture(autouse=True)
def no_real_embedder() -> Iterator[None]:
    """Never load the real model in tests, even when EMBEDDING_MODEL_PATH is set.

    Tests that want an embedder install a fake with
    ``app.dependency_overrides[get_embedder] = ...`` after this fixture has run.
    """
    app.dependency_overrides[get_embedder] = lambda: None
    yield
    app.dependency_overrides.pop(get_embedder, None)


async def set_stock_policy(store_id: str, policy: str) -> None:
    """Puts a store on any policy. The API only offers "warn" for now, but
    checkout still honours "allow" and "block", so tests set those directly."""
    async with async_session_factory() as session:
        await session.execute(
            text("UPDATE stores SET stock_policy = :policy WHERE id = :store_id"),
            {"policy": policy, "store_id": store_id},
        )
        await session.commit()


async def bootstrap_test_store(
    client: AsyncClient,
    uid: str = "test-owner-uid",
    phone: str = "+919876543210",
    store_name: str = "Test Supermarket",
    store_type: str = "general_retail",
    display_name: str = "Test Owner",
) -> tuple[str, str, dict[str, str]]:
    token = f"fake-token:{uid}:{phone}"
    idem_key = str(uuid.uuid4())
    res = await client.post(
        "/api/v1/auth/bootstrap",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": idem_key,
        },
        json={"display_name": display_name},
    )
    assert res.status_code in (200, 201), res.text

    store_idem_key = str(uuid.uuid4())
    res_store = await client.post(
        "/api/v1/stores",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": store_idem_key,
        },
        json={"name": store_name, "store_type": store_type},
    )
    assert res_store.status_code in (200, 201), res_store.text
    store_id = str(res_store.json()["id"])
    headers = {
        "Authorization": f"Bearer {token}",
        "X-Store-ID": store_id,
    }
    return token, store_id, headers


@pytest.fixture
def log_events() -> Iterator[list[dict[str, Any]]]:
    """Capture structured log events (after the full processor chain) in a list."""
    events: list[dict[str, Any]] = []
    clear_request_context()
    configure_logging(log_format="json", level="DEBUG", sink=events.append)
    yield events
    clear_request_context()
    settings = get_settings()
    configure_logging(log_format=settings.LOG_FORMAT, level=settings.LOG_LEVEL)
