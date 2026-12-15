"""Backend lifespan for bot workers and the checkpoint connection."""

import asyncio
from collections.abc import AsyncIterator
from contextlib import AsyncExitStack, asynccontextmanager
from typing import Any

import httpx
from fastapi import FastAPI
from langgraph.checkpoint.postgres.aio import AsyncPostgresSaver
from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool

from src.bot.agent.llm_understand import build_understander, llm_configured
from src.bot.agent.runner import AgentRunner
from src.bot.onboarding import provisioning
from src.bot.poller import Poller
from src.bot.service import BotService, StoreRegistry
from src.bot.whatsapp.client import CloudApiClient
from src.bot.whatsapp.gateway import WhatsAppNumbers
from src.bot.whatsapp.sender import WhatsAppSender
from src.devices.push import get_push_sender
from src.shared.config import Settings
from src.shared.database import async_session_factory


async def open_checkpointer(
    resources: AsyncExitStack, database_url: str, max_size: int
) -> AsyncPostgresSaver:
    """A checkpointer on a small pool that checks each connection before handing it out.

    A single long-lived connection (from_conn_string) stays broken after Cloud SQL
    restarts or drops it, and every later turn fails until the instance is recycled.
    """
    url = database_url.replace("postgresql+psycopg://", "postgresql://", 1)
    pool: AsyncConnectionPool[Any] = AsyncConnectionPool(
        url,
        min_size=1,
        max_size=max_size,
        kwargs={"autocommit": True, "prepare_threshold": 0, "row_factory": dict_row},
        check=AsyncConnectionPool.check_connection,
        open=False,
    )
    await pool.open(wait=True)
    resources.push_async_callback(pool.close)
    checkpointer = AsyncPostgresSaver(pool)
    await checkpointer.setup()
    return checkpointer


@asynccontextmanager
async def start_bot(
    app: FastAPI,
    settings: Settings,
    *,
    registry: StoreRegistry | None = None,
    checkpointer: Any = None,
    whatsapp_transport: httpx.AsyncBaseTransport | None = None,
) -> AsyncIterator[None]:
    numbers = WhatsAppNumbers.parse(settings.WHATSAPP_NUMBERS)
    async with AsyncExitStack() as resources:
        if registry is None:
            registry = await StoreRegistry.from_numbers(
                numbers.by_number.values(), async_session_factory, get_push_sender()
            )
        resources.push_async_callback(registry.aclose)

        if checkpointer is None:
            # One connection per concurrent turn, plus one for the poller.
            checkpointer = await open_checkpointer(
                resources, settings.DATABASE_URL, settings.BOT_MAX_CONCURRENT_TURNS + 1
            )

        runner = AgentRunner(checkpointer)
        understand = build_understander() if llm_configured() else None
        service = BotService(
            registry,
            runner,
            async_session_factory,
            understand,
            max_turns=settings.BOT_MAX_CONCURRENT_TURNS,
        )
        poller = Poller(registry, async_session_factory, runner, settings.BOT_POLL_SECONDS)
        sender = None
        token = settings.WHATSAPP_ACCESS_TOKEN
        if numbers.by_number and token is not None:
            client = CloudApiClient(
                token.get_secret_value(),
                settings.WHATSAPP_GRAPH_VERSION,
                transport=whatsapp_transport,
            )
            resources.push_async_callback(client.aclose)
            sender = WhatsAppSender(
                async_session_factory, client, numbers, settings.WHATSAPP_SEND_SECONDS
            )

        app.state.bot_sessionmaker = async_session_factory
        app.state.bot_service = service
        tasks = [
            asyncio.create_task(poller.run_forever()),
            asyncio.create_task(provisioning.run_forever()),
        ]
        if sender is not None:
            app.state.whatsapp_sender = sender
            tasks.append(asyncio.create_task(sender.run_forever()))
        try:
            yield
        finally:
            del app.state.bot_service
            del app.state.bot_sessionmaker
            if sender is not None:
                del app.state.whatsapp_sender
            for task in tasks:
                task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)
