"""Bot endpoints mounted on the retail backend."""

import secrets
import uuid
from typing import TYPE_CHECKING, Annotated, Any, Literal

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request
from pydantic import BaseModel, Field

from src.bot.agent.messages import encode
from src.bot.agent.types import Incoming
from src.bot.conversations import take_pending
from src.bot.errors import UnknownStore
from src.bot.whatsapp.gateway import WhatsAppNumbers, whatsapp_router
from src.shared.config import Settings
from src.shared.errors import ValidationException
from src.shared.security import normalize_phone_number

if TYPE_CHECKING:
    # Not imported at runtime: the service loads LangGraph, which a backend running
    # with BOT_ENABLED=false should not pay for.
    from src.bot.service import BotService


class InboundMessage(BaseModel):
    store_id: uuid.UUID
    phone: str
    kind: Literal["text", "reply"]
    text: str = ""
    id: str = ""
    message_id: str | None = Field(default=None, max_length=100)


def normalize_inbound_phone(phone: str) -> str:
    try:
        return normalize_phone_number(phone)
    except ValidationException as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from None


def bot_router(settings: Settings) -> APIRouter:
    router = APIRouter()
    numbers = (
        WhatsAppNumbers.parse(settings.WHATSAPP_NUMBERS)
        if settings.BOT_ENABLED
        else WhatsAppNumbers({})
    )
    router.include_router(whatsapp_router(settings, numbers))

    def service_for_request(
        request: Request, authorization: str | None = Header(default=None)
    ) -> "BotService":
        service: BotService | None = getattr(request.app.state, "bot_service", None)
        if service is None:
            raise HTTPException(status_code=503, detail="bot disabled")
        token = settings.BOT_INBOUND_TOKEN.get_secret_value() if settings.BOT_INBOUND_TOKEN else ""
        scheme, _, given = (authorization or "").partition(" ")
        if not token or scheme.lower() != "bearer" or not secrets.compare_digest(given, token):
            raise HTTPException(status_code=401, detail="unauthorized")
        return service

    @router.post("/bot/messages")
    async def messages(
        body: InboundMessage,
        service: Annotated[Any, Depends(service_for_request)],  # a BotService
    ) -> dict[str, Any]:
        phone = normalize_inbound_phone(body.phone)
        try:
            replies = await service.handle(
                body.store_id, phone, Incoming(body.kind, body.text, body.id, body.message_id)
            )
        except UnknownStore:
            raise HTTPException(status_code=404, detail="unknown store") from None
        return {"replies": [encode(message) for message in replies]}

    @router.get("/bot/pending", dependencies=[Depends(service_for_request)])
    async def pending(
        request: Request, store_id: uuid.UUID = Query(...), phone: str = Query(...)
    ) -> dict[str, Any]:
        phone = normalize_inbound_phone(phone)
        async with request.app.state.bot_sessionmaker() as db, db.begin():
            messages = await take_pending(db, store_id=store_id, phone=phone)
        return {"messages": [encode(message) for message in messages]}

    return router
