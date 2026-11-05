"""Authentication for the bot allowlist: the store comes from the key itself."""

import uuid
from dataclasses import dataclass
from datetime import timedelta

from fastapi import Depends, Header
from sqlalchemy import or_, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot_api import keys
from src.bot_api.models import BotKey
from src.shared.database import get_db_session
from src.shared.errors import BotKeyRequiredException
from src.shared.models import utc_now

LAST_USED_THROTTLE = timedelta(minutes=5)


@dataclass(frozen=True)
class BotCaller:
    store_id: uuid.UUID
    key_id: uuid.UUID


async def get_bot_caller(
    x_bot_key: str | None = Header(None, alias="X-Bot-Key"),
    db: AsyncSession = Depends(get_db_session),
) -> BotCaller:
    if x_bot_key is None or not x_bot_key.strip():
        raise BotKeyRequiredException()

    row = await keys.authenticate(db, x_bot_key.strip())

    now = utc_now()
    await db.execute(
        update(BotKey)
        .where(
            BotKey.id == row.id,
            or_(
                BotKey.last_used_at.is_(None),
                BotKey.last_used_at < now - LAST_USED_THROTTLE,
            ),
        )
        .values(last_used_at=now)
    )
    await db.commit()

    return BotCaller(store_id=row.store_id, key_id=row.id)
