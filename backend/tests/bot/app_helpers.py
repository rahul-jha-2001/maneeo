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
    wake_sender: bool = False,
) -> FastAPI:
    """``wake_sender`` off keeps queued replies pending until a test runs the sender
    itself, instead of racing a send it started in the background."""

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
            if not wake_sender:
                app.state.bot_service.wake_sender = None
            yield

    app = FastAPI(lifespan=lifespan)
    app.include_router(bot_router(settings))
    return app
