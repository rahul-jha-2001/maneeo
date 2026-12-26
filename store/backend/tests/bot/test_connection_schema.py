"""PostgreSQL guarantees for store-owned WhatsApp routes."""

import asyncio
import uuid
from datetime import timedelta

import pytest
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.models import BotConversation
from src.bot.onboarding.models import StoreWhatsAppConnection, WhatsAppCredential
from src.shared.database import async_session_factory
from src.shared.models import utc_now
from tests.bot.conftest import new_store
from tests.migration_helpers import MigrationDatabase


async def reserve(db: AsyncSession, store: uuid.UUID, number: str = "phone") -> uuid.UUID:

    route = StoreWhatsAppConnection(
        store_id=store,
        meta_phone_number_id=number,
        meta_waba_id="waba",
        display_phone_number="+91 90000 00000",
        status="provisioning",
        provisioning_step="verified",
        provisioning_deadline=utc_now() + timedelta(days=1),
    )
    db.add(route)
    await db.flush()
    return route.id


async def test_one_concurrent_claim_wins(store_id: uuid.UUID) -> None:
    other = await new_store()
    barrier = asyncio.Barrier(2)

    async def claim(store: uuid.UUID) -> bool:
        async with async_session_factory() as session:
            await session.connection()
            await asyncio.wait_for(barrier.wait(), timeout=5)
            try:
                await reserve(session, store)
                await session.commit()
            except IntegrityError as exc:
                assert "uq_whatsapp_current_number" in str(exc.orig)
                return False
            return True

    assert sorted(await asyncio.gather(claim(store_id), claim(other))) == [False, True]


async def test_retirement_frees_store_and_number(db: AsyncSession, store_id: uuid.UUID) -> None:
    old = await reserve(db, store_id)
    with pytest.raises(IntegrityError, match="uq_whatsapp_current_store"):
        async with db.begin_nested():
            await reserve(db, store_id, "different")
    await db.execute(
        text("UPDATE store_whatsapp_connections SET status='retired' WHERE id=:id"), {"id": old}
    )
    await reserve(db, await new_store())
    await reserve(db, store_id, "different")


async def test_rejects_foreign_store_connection(db: AsyncSession, store_id: uuid.UUID) -> None:
    route = await reserve(db, store_id)
    db.add(
        BotConversation(
            store_id=await new_store(), customer_phone="919000000000", whatsapp_connection_id=route
        )
    )
    with pytest.raises(IntegrityError, match="ForeignKeyViolation"):
        await db.flush()


@pytest.mark.parametrize("missing", ["credential_ref", "activated_at", "provisioning_step"])
async def test_active_requires_ready_credential_and_timestamp(
    db: AsyncSession, store_id: uuid.UUID, missing: str
) -> None:

    credential = WhatsAppCredential(
        store_id=store_id,
        key_version="v1",
        wrapped_data_key=b"wrapped",
        encrypted_payload=b"sealed",
    )
    db.add(credential)
    route = await db.get(StoreWhatsAppConnection, await reserve(db, store_id))
    assert route
    assert route.last_progress_at == route.created_at
    route.status = "active"
    route.credential_ref = credential.id
    route.activated_at = utc_now()
    route.provisioning_step = "ready"
    await db.flush()
    setattr(route, missing, "verified" if missing == "provisioning_step" else None)
    with pytest.raises(IntegrityError, match="CheckViolation"):
        await db.flush()


def upgrade(db: MigrationDatabase, revision: str) -> None:
    result = db.run_alembic("upgrade", revision)
    assert result.returncode == 0, result.stderr


def test_fresh_schema_has_validated_store_references(migration_db: MigrationDatabase) -> None:
    upgrade(migration_db, "head")
    assert (
        migration_db.scalar("""
        SELECT count(DISTINCT conrelid) FROM pg_constraint
        WHERE confrelid=to_regclass('store_whatsapp_connections') AND convalidated
        AND conrelid IN ('bot_conversations'::regclass, 'bot_chat_messages'::regclass,
                         'orders'::regclass, 'bot_outbox'::regclass)
        AND cardinality(conkey)=2
    """)
        == 4
    )
    assert migration_db.scalar("SELECT to_regclass('whatsapp_signup_sessions')")
    assert (
        migration_db.scalar("""SELECT is_nullable FROM information_schema.columns
        WHERE table_name='store_whatsapp_connections' AND column_name='last_progress_at'""")
        == "NO"
    )


def test_upgrade_classifies_legacy_messages(migration_db: MigrationDatabase) -> None:
    upgrade(migration_db, "a4b5c6d7e8f9")
    store, chat = uuid.uuid4(), uuid.uuid4()
    migration_db.execute(
        """
        INSERT INTO stores (id, name, currency_code, join_code, store_type, created_at, updated_at)
        VALUES (%s, 'Shop', 'INR', 'WA1234', 'kirana_grocery', now(), now())
    """,
        (store,),
    )
    migration_db.execute(
        """
        INSERT INTO bot_conversations
            (id, store_id, customer_phone, thread_seq, last_message_at)
        VALUES (%s, %s, '919000000000', 1, now())
    """,
        (chat, store),
    )
    for direction, status in [("in", None), ("out", "pending"), ("out", "sent"), ("out", "failed")]:
        migration_db.execute(
            """
            INSERT INTO bot_chat_messages
                (id, store_id, conversation_id, direction, kind, body, send_status)
            VALUES (%s, %s, %s, %s, 'text', %s, %s)
        """,
            (uuid.uuid4(), store, chat, direction, status or "incoming", status),
        )
    upgrade(migration_db, "head")
    assert (
        migration_db.scalar("SELECT send_status FROM bot_chat_messages WHERE body='pending'")
        == "failed"
    )
    assert migration_db.scalar("""
        SELECT jsonb_object_agg(body, jsonb_build_array(author, send_status, failure_reason))
        FROM bot_chat_messages WHERE whatsapp_connection_id IS NULL
    """) == {
        "incoming": ["customer", None, None],
        "pending": ["bot", "failed", "legacy_route_removed"],
        "sent": ["bot", "sent", None],
        "failed": ["bot", "failed", None],
    }
