"""whatsapp-import links an operator-owned Cloud API number to a store."""

import uuid

import httpx
import pytest
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.admin.commands import AdminCommandError, whatsapp_import
from src.bot.onboarding import credentials, meta_client
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.models import WhatsAppCredential
from src.shared.config import get_settings
from tests.bot.conftest import connect

TOKEN = "operator-token"


class FakeMeta:
    def __init__(self) -> None:
        self.lookup_error: int | None = None
        self.subscribed = False
        self.posts = 0

    def __call__(self, r: httpx.Request) -> httpx.Response:
        assert r.headers["authorization"] == "Bearer " + TOKEN
        path = r.url.path
        if path.endswith("/phone_numbers"):
            if self.lookup_error:
                return httpx.Response(400, json={"error": {"code": self.lookup_error}})
            return httpx.Response(
                200,
                json={
                    "data": [
                        {
                            "id": "555",
                            "display_phone_number": "+91 98111 00001",
                            "verified_name": "Test Store",
                            "is_on_biz_app": False,
                            "platform_type": "CLOUD_API",
                        }
                    ]
                },
            )
        if path.endswith("/subscribed_apps") and r.method == "GET":
            apps = [{"whatsapp_business_api_data": {"id": "app"}}] if self.subscribed else []
            return httpx.Response(200, json={"data": apps})
        if path.endswith("/subscribed_apps") and r.method == "POST":
            self.posts += 1
            self.subscribed = True
            return httpx.Response(200, json={"success": True})
        raise AssertionError(f"unexpected {r.method} {path}")


@pytest.fixture
def fake(monkeypatch: pytest.MonkeyPatch, wrapping_key: None) -> FakeMeta:
    monkeypatch.setattr(get_settings(), "META_APP_ID", "app")
    meta = FakeMeta()
    monkeypatch.setattr(meta_client, "transport", lambda: httpx.MockTransport(meta))
    return meta


async def count(db: AsyncSession) -> int:
    return await db.scalar(select(func.count()).select_from(Connection)) or 0


async def test_import_creates_an_active_route(
    db: AsyncSession, store_id: uuid.UUID, fake: FakeMeta
) -> None:
    cid = await whatsapp_import(db, store_id, " waba ", "555", TOKEN + "\n")

    c = await db.get(Connection, cid)
    assert c and c.store_id == store_id and c.status == "active"
    assert c.provisioning_step == "ready" and c.activated_at is not None
    assert (c.meta_waba_id, c.meta_phone_number_id) == ("waba", "555")
    assert (c.display_phone_number, c.verified_name) == ("+91 98111 00001", "Test Store")
    secret = await db.get(WhatsAppCredential, c.credential_ref)
    assert secret and secret.store_id == store_id
    assert credentials.open_token(secret) == TOKEN
    assert fake.posts == 1


async def test_import_keeps_an_existing_subscription(
    db: AsyncSession, store_id: uuid.UUID, fake: FakeMeta
) -> None:
    fake.subscribed = True
    await whatsapp_import(db, store_id, "waba", "555", TOKEN)
    assert fake.posts == 0


@pytest.mark.parametrize(
    ("number", "error", "message"),
    [
        ("999", None, "not in this WhatsApp account"),
        ("555", 190, "code 190"),
    ],
)
async def test_import_refuses_unknown_numbers_and_bad_tokens(
    db: AsyncSession,
    store_id: uuid.UUID,
    fake: FakeMeta,
    number: str,
    error: int | None,
    message: str,
) -> None:
    fake.lookup_error = error
    with pytest.raises(AdminCommandError, match=message) as raised:
        await whatsapp_import(db, store_id, "waba", number, TOKEN)
    assert TOKEN not in str(raised.value)
    assert await count(db) == 0 and fake.posts == 0


async def test_import_refuses_a_store_or_number_already_connected(
    db: AsyncSession, store_id: uuid.UUID, fake: FakeMeta
) -> None:
    from tests.bot.conftest import new_store

    existing = await connect(db, store_id, "555")
    for store in (store_id, await new_store()):
        with pytest.raises(AdminCommandError, match=str(existing)):
            await whatsapp_import(db, store, "waba", "555", TOKEN)
    assert await count(db) == 1 and fake.posts == 0


async def test_import_refuses_an_unknown_store(db: AsyncSession, fake: FakeMeta) -> None:
    with pytest.raises(AdminCommandError, match="No store"):
        await whatsapp_import(db, uuid.uuid4(), "waba", "555", TOKEN)


def test_cli_reads_the_token_from_stdin(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    import io

    from src.admin import __main__ as cli

    seen: list[tuple[object, ...]] = []

    async def fake_import(db: object, *args: object) -> uuid.UUID:
        seen.append(args)
        if args[1] == "bad":
            raise AdminCommandError("That phone number ID is not in this WhatsApp account.")
        return uuid.UUID(int=7)

    monkeypatch.setattr(cli, "whatsapp_import", fake_import)
    store = uuid.uuid4()
    monkeypatch.setattr("sys.stdin", io.StringIO(TOKEN + "\n"))
    assert cli.main(["whatsapp-import", str(store), "waba", "555"]) == 0
    assert seen == [(store, "waba", "555", TOKEN + "\n")]
    assert str(uuid.UUID(int=7)) in capsys.readouterr().out

    monkeypatch.setattr("sys.stdin", io.StringIO(TOKEN))
    assert cli.main(["whatsapp-import", str(store), "bad", "555"]) == 1
    assert "not in this WhatsApp account" in capsys.readouterr().err
