from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any

import httpx
from fastapi import FastAPI

from src.bot.lifespan import start_bot
from src.bot.routes import bot_router
from src.bot.service import StoreRegistry
from src.shared.config import Settings
from tests.bot.fake_retail import FakeRetail, plain_understand


def create_bot_test_app(
    settings: Settings,
    retail: FakeRetail,
    *,
    checkpointer: Any = None,
    whatsapp_transport: httpx.AsyncBaseTransport | None = None,
    voice: Any = None,
    understand: Any = plain_understand,
) -> FastAPI:
    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        registry = StoreRegistry({retail.store_id: (retail.name, retail)})
        async with start_bot(
            app,
            settings,
            registry=registry,
            checkpointer=checkpointer,
            whatsapp_transport=whatsapp_transport,
            voice=voice,
            understand=understand,
        ):
            yield

    app = FastAPI(lifespan=lifespan)
    app.include_router(bot_router(settings))
    return app
