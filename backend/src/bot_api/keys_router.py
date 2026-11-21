import uuid

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.retail.schemas import (
    BotKeyInfo,
    BotKeyList,
    CreateBotKeyRequest,
    CreatedBotKey,
)
from src.bot_api import keys
from src.shared.database import get_db_session
from src.stores.dependencies import TenantContext, require_store_owner

bot_keys_router = APIRouter(prefix="/api/v1/bot-keys", tags=["bot-keys"])


@bot_keys_router.post("", response_model=CreatedBotKey, status_code=status.HTTP_201_CREATED)
async def create_bot_key(
    payload: CreateBotKeyRequest,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_store_owner),
) -> CreatedBotKey:
    row, key = await keys.create_key(
        db,
        store_id=tenant.store_id,
        user_id=tenant.user_id,
        label=payload.label,
    )
    await db.commit()
    return CreatedBotKey(
        id=row.id,
        key=key,
        key_prefix=row.key_prefix,
        label=row.label,
        created_at=row.created_at,
    )


@bot_keys_router.get("", response_model=BotKeyList)
async def list_bot_keys(
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_store_owner),
) -> BotKeyList:
    rows = await keys.list_keys(db, tenant.store_id)
    return BotKeyList(keys=[BotKeyInfo.model_validate(row) for row in rows])


@bot_keys_router.delete("/{key_id}", status_code=status.HTTP_204_NO_CONTENT)
async def revoke_bot_key(
    key_id: uuid.UUID,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_store_owner),
) -> Response:
    await keys.revoke_key(db, store_id=tenant.store_id, key_id=key_id)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
