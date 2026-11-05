"""The bot allowlist. Every route on this router authenticates with X-Bot-Key."""

from fastapi import APIRouter, Depends, Request, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot_api.catalogue import load_bot_catalogue, load_revisions
from src.bot_api.dependencies import BotCaller, get_bot_caller
from src.bot_api.schemas import BotCatalogue, BotStore
from src.shared.database import get_db_session
from src.shared.errors import StoreNotFoundException
from src.stores.models import Store

bot_router = APIRouter(prefix="/api/v1/bot", tags=["bot"])


@bot_router.get("/store", response_model=BotStore)
async def get_bot_store(
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotStore:
    store = await db.get(Store, caller.store_id)
    if store is None:
        raise StoreNotFoundException()
    return BotStore(store_id=store.id, name=store.name)


@bot_router.get("/catalogue", response_model=BotCatalogue)
async def get_bot_catalogue(
    request: Request,
    response: Response,
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotCatalogue | Response:
    catalog_revision, stock_revision = await load_revisions(db, caller.store_id)
    etag = f'"c{catalog_revision}-s{stock_revision}"'
    if request.headers.get("If-None-Match") == etag:
        return Response(status_code=304, headers={"ETag": etag})

    body = await load_bot_catalogue(db, caller.store_id)
    response.headers["ETag"] = etag
    return body
