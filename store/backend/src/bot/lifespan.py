"""Backend lifespan for bot workers and the checkpoint connection."""

import asyncio
import logging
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
from src.bot.onboarding import credentials, provisioning
from src.bot.poller import Poller
from src.bot.service import BotService, StoreRegistry, Understand
from src.bot.whatsapp.client import CloudApiClient
from src.bot.whatsapp.sender import WhatsAppSender
from src.bot.whatsapp.voice import VoiceNotes, sarvam_transcriber
from src.devices.push import get_push_sender
from src.shared.config import Settings
from src.shared.database import async_session_factory

logger = logging.getLogger(__name__)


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
    voice: VoiceNotes | None = None,
    understand: Understand | None = None,
) -> AsyncIterator[None]:
    # Fail startup before allocating database pools or starting any workers.
    if settings.BOT_ENABLED:
        credentials.validate_signup_config(settings)
    async with AsyncExitStack() as resources:
        registry = registry or StoreRegistry({})
        registry.enable_lookup(async_session_factory, get_push_sender())
        resources.push_async_callback(registry.aclose)

        if checkpointer is None:
            # One connection per concurrent turn, plus one for the poller.
            checkpointer = await open_checkpointer(
                resources, settings.DATABASE_URL, settings.BOT_MAX_CONCURRENT_TURNS + 1
            )

        runner = AgentRunner(checkpointer)
        if understand is None and llm_configured():
            understand = build_understander()
        if settings.BOT_ENABLED and understand is None:
            # Without the model the bot takes no orders; customers are told it is down.
            logger.error("bot.llm_not_configured provider=%s", settings.AGENT_LLM_PROVIDER)
        if voice is None and settings.SARVAM_API_KEY is not None:
            voice = VoiceNotes(
                sarvam_transcriber(settings.SARVAM_API_KEY.get_secret_value()),
                settings.WHATSAPP_GRAPH_VERSION,
            )
        if voice is not None:
            resources.push_async_callback(voice.aclose)
        service = BotService(
            registry,
            runner,
            async_session_factory,
            understand,
            max_turns=settings.BOT_MAX_CONCURRENT_TURNS,
            voice=voice,
        )
        poller = Poller(registry, async_session_factory, runner, settings.BOT_POLL_SECONDS)
        client = CloudApiClient(settings.WHATSAPP_GRAPH_VERSION, transport=whatsapp_transport)
        resources.push_async_callback(client.aclose)
        sender = WhatsAppSender(async_session_factory, client, settings.WHATSAPP_SEND_SECONDS)

        app.state.bot_sessionmaker = async_session_factory
        app.state.bot_service = service
        tasks = [
            asyncio.create_task(poller.run_forever()),
            asyncio.create_task(provisioning.run_forever()),
        ]
        if sender is not None:
            app.state.whatsapp_sender = sender
            service.wake_sender = sender.wake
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
