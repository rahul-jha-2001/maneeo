"""FastAPI app: the inbound API the WhatsApp gateway calls, and the background poller."""

import asyncio
import logging
import secrets
import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any, Literal

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request
from langgraph.checkpoint.postgres.aio import AsyncPostgresSaver
from pydantic import BaseModel, Field

from maneeo_bot.agent.llm_understand import build_understander, llm_configured
from maneeo_bot.agent.messages import encode
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming
from maneeo_bot.config import BotSettings, get_settings
from maneeo_bot.conversations import take_pending
from maneeo_bot.db import make_engine, make_session_factory
from maneeo_bot.phones import InvalidPhone, normalize
from maneeo_bot.poller import Poller
from maneeo_bot.service import BotService, StoreRegistry, UnknownStore
from maneeo_bot.whatsapp.client import CloudApiClient
from maneeo_bot.whatsapp.gateway import WhatsAppNumbers, whatsapp_router
from maneeo_bot.whatsapp.sender import WhatsAppSender

logger = logging.getLogger(__name__)


class InboundMessage(BaseModel):
    store_id: uuid.UUID
    phone: str
    kind: Literal["text", "reply"]
    text: str = ""
    id: str = ""  # the tapped button
    message_id: str | None = Field(default=None, max_length=100)  # the wamid


def _checkpoint_url(url: str) -> str:
    """AsyncPostgresSaver wants a plain postgresql:// URL (no driver part)."""
    return url.replace("postgresql+psycopg://", "postgresql://", 1)


def _keys(settings: BotSettings) -> list[str]:
    raw = settings.MANEEO_BOT_KEYS.get_secret_value() if settings.MANEEO_BOT_KEYS else ""
    return [key.strip() for key in raw.split(",") if key.strip()]


def create_app(
    settings: BotSettings | None = None,
    *,
    transport: httpx.AsyncBaseTransport | None = None,
    whatsapp_transport: httpx.AsyncBaseTransport | None = None,
    checkpointer: Any = None,
) -> FastAPI:
    """`transport` and `checkpointer` are test seams: a fake backend and InMemorySaver."""
    cfg = settings or get_settings()

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        engine = make_engine(cfg.BOT_DATABASE_URL)
        sessionmaker = make_session_factory(engine)
        registry = await StoreRegistry.from_keys(_keys(cfg), cfg.MANEEO_API_URL, transport)
        saver_cm = None
        saver = checkpointer
        if saver is None:
            saver_cm = AsyncPostgresSaver.from_conn_string(_checkpoint_url(cfg.BOT_DATABASE_URL))
            saver = await saver_cm.__aenter__()
            await saver.setup()
        runner = AgentRunner(saver)
        understand = build_understander() if llm_configured() else None
        app.state.sessionmaker = sessionmaker
        app.state.service = BotService(registry, runner, sessionmaker, understand)
        poller = Poller(registry, sessionmaker, runner, cfg.BOT_POLL_SECONDS)
        task = asyncio.create_task(poller.run_forever())
        sender_task = None
        cloud_client = None
        if numbers.by_number and cfg.WHATSAPP_ACCESS_TOKEN:
            cloud_client = CloudApiClient(
                cfg.WHATSAPP_ACCESS_TOKEN.get_secret_value(),
                cfg.WHATSAPP_GRAPH_VERSION,
                transport=whatsapp_transport,
            )
            app.state.whatsapp_sender = WhatsAppSender(
                sessionmaker, cloud_client, numbers, cfg.WHATSAPP_SEND_SECONDS
            )
            sender_task = asyncio.create_task(app.state.whatsapp_sender.run_forever())
        try:
            yield
        finally:
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)
            if sender_task is not None:
                sender_task.cancel()
                await asyncio.gather(sender_task, return_exceptions=True)
            if cloud_client is not None:
                await cloud_client.aclose()
            if saver_cm is not None:
                await saver_cm.__aexit__(None, None, None)
            await registry.aclose()
            await engine.dispose()

    numbers = WhatsAppNumbers.parse(cfg.WHATSAPP_NUMBERS)
    app = FastAPI(title="Maneeo bot", lifespan=lifespan)
    app.include_router(whatsapp_router(cfg, numbers))

    def require_token(authorization: str | None = Header(default=None)) -> None:
        token = cfg.BOT_INBOUND_TOKEN.get_secret_value() if cfg.BOT_INBOUND_TOKEN else ""
        scheme, _, given = (authorization or "").partition(" ")
        ok = bool(token) and scheme.lower() == "bearer" and secrets.compare_digest(given, token)
        if not ok:
            raise HTTPException(status_code=401, detail="unauthorized")

    @app.get("/health")
    async def health() -> dict[str, bool]:
        return {"ok": True}

    @app.post("/messages", dependencies=[Depends(require_token)])
    async def messages(body: InboundMessage, request: Request) -> dict[str, Any]:
        try:
            phone = normalize(body.phone)
        except InvalidPhone as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from None
        try:
            replies = await request.app.state.service.handle(
                body.store_id, phone, Incoming(body.kind, body.text, body.id, body.message_id)
            )
        except UnknownStore:
            raise HTTPException(status_code=404, detail="unknown store") from None
        return {"replies": [encode(m) for m in replies]}

    @app.get("/pending", dependencies=[Depends(require_token)])
    async def pending(
        request: Request, store_id: uuid.UUID = Query(...), phone: str = Query(...)
    ) -> dict[str, Any]:
        try:
            normalize(phone)
        except InvalidPhone as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from None
        async with request.app.state.sessionmaker() as db, db.begin():
            msgs = await take_pending(db, store_id=store_id, phone=phone)
        return {"messages": [encode(m) for m in msgs]}

    return app
