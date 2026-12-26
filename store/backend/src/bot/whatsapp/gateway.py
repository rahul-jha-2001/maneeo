"""Verified inbound Meta webhooks and store routing."""

import hashlib
import hmac
import logging
from dataclasses import dataclass
from typing import Any

from fastapi import APIRouter, BackgroundTasks, HTTPException, Request
from fastapi.responses import PlainTextResponse
from sqlalchemy import select, update

from src.bot.agent.types import Incoming
from src.bot.models import BotChatMessage
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.provisioning import retire
from src.shared.config import Settings
from src.shared.errors import ValidationException
from src.shared.models import utc_now
from src.shared.security import normalize_phone_number

logger = logging.getLogger(__name__)

# Message types a customer sends on purpose that the bot cannot read yet.
UNSUPPORTED_KINDS = frozenset({"image", "video", "document", "sticker", "location", "contacts"})


@dataclass(frozen=True)
class WebhookMessage:
    store_phone_number_id: str
    customer_phone: str
    incoming: Incoming
    store_display_phone: str | None = None


def signature_ok(raw: bytes, header: str | None, secret: str) -> bool:
    if not header or not secret:
        return False
    expected = "sha256=" + hmac.new(secret.encode(), raw, hashlib.sha256).hexdigest()
    return hmac.compare_digest(header, expected)


def parse_webhook(body: dict[str, Any]) -> list[WebhookMessage]:
    if body.get("object") != "whatsapp_business_account":
        return []
    result: list[WebhookMessage] = []
    for entry in body.get("entry", []):
        for change in entry.get("changes", []):
            if change.get("field", "messages") != "messages":
                continue
            value = change.get("value", {})
            metadata = value.get("metadata", {})
            store_phone_number_id = metadata.get("phone_number_id")
            store_display_phone = metadata.get("display_phone_number")
            if not isinstance(store_phone_number_id, str):
                continue
            for message in value.get("messages", []):
                raw_phone = message.get("from")
                wamid = message.get("id")
                if not isinstance(raw_phone, str) or not isinstance(wamid, str):
                    continue
                try:
                    customer_phone = normalize_phone_number("+" + raw_phone.lstrip("+"))
                except ValidationException:
                    continue
                kind = message.get("type")
                if kind == "text":
                    body_text = message.get("text", {}).get("body")
                    if not isinstance(body_text, str):
                        continue
                    incoming = Incoming("text", body_text, message_id=wamid)
                elif kind == "interactive":
                    interaction = message.get("interactive", {})
                    reply = interaction.get(interaction.get("type"), {})
                    reply_id = reply.get("id")
                    if not isinstance(reply_id, str) or interaction.get("type") not in (
                        "button_reply",
                        "list_reply",
                    ):
                        continue
                    incoming = Incoming("reply", id=reply_id, message_id=wamid)
                elif kind == "audio":
                    media_id = message.get("audio", {}).get("id")
                    if not isinstance(media_id, str) or not media_id:
                        continue
                    incoming = Incoming("audio", message_id=wamid, media_id=media_id)
                elif kind in UNSUPPORTED_KINDS:
                    # Answer instead of going silent: the customer is told to type.
                    incoming = Incoming("unsupported", message_id=wamid, media_type=kind)
                else:
                    # Reactions, system notices and unknown types need no answer.
                    logger.info("ignoring WhatsApp message type %s", kind)
                    continue
                result.append(
                    WebhookMessage(
                        store_phone_number_id=store_phone_number_id,
                        customer_phone=customer_phone,
                        incoming=incoming,
                        store_display_phone=store_display_phone
                        if isinstance(store_display_phone, str)
                        else None,
                    )
                )
    return result


def whatsapp_router(settings: Settings) -> APIRouter:
    router = APIRouter()

    @router.get("/whatsapp/webhook")
    async def verify(request: Request) -> PlainTextResponse:
        params = request.query_params
        secret = (
            settings.WHATSAPP_VERIFY_TOKEN.get_secret_value()
            if settings.WHATSAPP_VERIFY_TOKEN
            else ""
        )
        provided = params.get("hub.verify_token", "")
        if (
            not secret
            or params.get("hub.mode") != "subscribe"
            or not hmac.compare_digest(secret, provided)
            or "hub.challenge" not in params
        ):
            raise HTTPException(status_code=403, detail="verification failed")
        return PlainTextResponse(params["hub.challenge"])

    async def process(request: Request, body: dict[str, Any]) -> None:
        factory = request.app.state.bot_sessionmaker
        if body.get("object") != "whatsapp_business_account":
            return
        for entry in body.get("entry", []):
            for change in entry.get("changes", []):
                field = change.get("field", "messages")
                value = change.get("value", {})
                if field == "account_update":
                    if value.get("event") in ("PARTNER_REMOVED", "ACCOUNT_OFFBOARDED"):
                        reason = (
                            value.get("reason")
                            or value.get("ban_info", {}).get("waba_ban_state")
                            or value["event"]
                        )
                        async with factory() as db, db.begin():
                            for route in await db.scalars(
                                select(Connection)
                                .where(
                                    Connection.meta_waba_id == entry.get("id"),
                                    Connection.status != "retired",
                                )
                                .order_by(Connection.id)
                                .with_for_update()
                            ):
                                await retire(db, route, str(reason))
                    continue
                if field not in ("messages", "smb_message_echoes"):
                    continue
                phone_id = value.get("metadata", {}).get("phone_number_id")
                if not isinstance(phone_id, str):
                    continue
                async with factory() as db, db.begin():
                    route = await db.scalar(
                        select(Connection).where(
                            Connection.meta_phone_number_id == phone_id,
                            Connection.status == "active",
                        )
                    )
                    if not route:
                        continue
                    delivered = [
                        r["id"]
                        for r in value.get("statuses", [])
                        if r.get("status") == "delivered" and r.get("id")
                    ]
                    if delivered:
                        await db.execute(
                            update(Connection)
                            .where(
                                Connection.id == route.id,
                                Connection.first_reply_verified_at.is_(None),
                                select(BotChatMessage.id)
                                .where(
                                    BotChatMessage.whatsapp_connection_id == route.id,
                                    BotChatMessage.author == "bot",
                                    BotChatMessage.direction == "out",
                                    BotChatMessage.outbox_event_id.is_(None),
                                    BotChatMessage.whatsapp_message_id.in_(delivered),
                                )
                                .exists(),
                            )
                            .values(first_reply_verified_at=utc_now())
                        )
                service = request.app.state.bot_service
                if field == "smb_message_echoes":
                    for echo in value.get("message_echoes", []):
                        to = echo.get("to")
                        mid = echo.get("id")
                        if not isinstance(to, str) or not isinstance(mid, str) or not mid:
                            continue
                        try:
                            customer = normalize_phone_number("+" + to.lstrip("+"))
                        except ValidationException:
                            continue
                        await service.owner_echo(
                            route.store_id,
                            route.id,
                            customer,
                            mid,
                            echo.get("text", {}).get("body", ""),
                            echo.get("type", "unknown"),
                            settings.WHATSAPP_OWNER_PAUSE_MINUTES,
                        )
                    continue
                for message in parse_webhook(
                    {"object": body["object"], "entry": [{"changes": [change]}]}
                ):
                    await service.handle(
                        route.store_id,
                        message.customer_phone,
                        message.incoming,
                        queue=True,
                        connection_id=route.id,
                    )

    @router.post("/whatsapp/webhook")
    async def receive(request: Request, background: BackgroundTasks) -> dict[str, bool]:
        if getattr(request.app.state, "bot_service", None) is None:
            raise HTTPException(status_code=503, detail="bot disabled")
        raw = await request.body()
        secret = (
            settings.WHATSAPP_APP_SECRET.get_secret_value() if settings.WHATSAPP_APP_SECRET else ""
        )
        if not signature_ok(raw, request.headers.get("X-Hub-Signature-256"), secret):
            raise HTTPException(status_code=401, detail="invalid signature")
        try:
            body = await request.json()
        except ValueError:
            raise HTTPException(status_code=400, detail="invalid JSON") from None
        if not isinstance(body, dict):
            raise HTTPException(status_code=400, detail="invalid payload")
        background.add_task(process, request, body)
        return {"ok": True}

    return router
