"""Bot key generation, storage and lifecycle."""

import hashlib
import secrets
import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot_api.models import BotKey
from src.shared.errors import (
    BotKeyLimitException,
    BotKeyNotFoundException,
    InvalidBotKeyException,
)
from src.shared.models import utc_now
from src.stores.models import Store

KEY_PREFIX = "mbk_"
KEY_LENGTH = 47
MAX_LIVE_KEYS = 2


def generate_key() -> str:
    """A new plaintext key: ``mbk_`` followed by 43 URL-safe characters."""
    return KEY_PREFIX + secrets.token_urlsafe(32)


def hash_key(key: str) -> str:
    return hashlib.sha256(key.encode()).hexdigest()


async def create_key(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    user_id: uuid.UUID | None,
    label: str,
) -> tuple[BotKey, str]:
    """Create a key and return it with its plaintext. Flushes, does not commit."""
    # Serialise key creation per store so two requests cannot both see one slot left.
    await db.scalar(select(Store).where(Store.id == store_id).with_for_update(key_share=True))

    live = await db.scalar(
        select(func.count())
        .select_from(BotKey)
        .where(BotKey.store_id == store_id, BotKey.revoked_at.is_(None))
    )
    if (live or 0) >= MAX_LIVE_KEYS:
        raise BotKeyLimitException()

    key = generate_key()
    row = BotKey(
        store_id=store_id,
        key_prefix=key[:12],
        key_hash=hash_key(key),
        label=label,
        created_by_user_id=user_id,
    )
    db.add(row)
    await db.flush()
    return row, key


async def authenticate(db: AsyncSession, key: str) -> BotKey:
    """Return the live key row for a presented key. Never echoes the key."""
    if not key.startswith(KEY_PREFIX) or len(key) != KEY_LENGTH:
        raise InvalidBotKeyException()
    row = await db.scalar(
        select(BotKey).where(
            BotKey.key_hash == hash_key(key),
            BotKey.revoked_at.is_(None),
        )
    )
    if row is None:
        raise InvalidBotKeyException()
    return row


async def list_keys(db: AsyncSession, store_id: uuid.UUID) -> list[BotKey]:
    """All keys for the store, newest first."""
    rows = await db.scalars(
        select(BotKey).where(BotKey.store_id == store_id).order_by(BotKey.created_at.desc())
    )
    return list(rows.all())


async def revoke_key(db: AsyncSession, *, store_id: uuid.UUID, key_id: uuid.UUID) -> None:
    """Revoke a key once. Repeating the call is a no-op. Flushes, does not commit."""
    row = await db.scalar(select(BotKey).where(BotKey.id == key_id, BotKey.store_id == store_id))
    if row is None:
        raise BotKeyNotFoundException()
    if row.revoked_at is None:
        row.revoked_at = utc_now()
        await db.flush()
