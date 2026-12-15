"""Verified inbound Meta webhooks and store routing."""

import hashlib
import hmac
import logging
import uuid
from dataclasses import dataclass
from typing import Any

from fastapi import APIRouter, BackgroundTasks, HTTPException, Request
from fastapi.responses import PlainTextResponse

from src.bot.agent.types import Incoming
from src.bot.errors import UnknownStore
from src.shared.config import Settings
from src.shared.errors import ValidationException
from src.shared.security import normalize_phone_number

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class WhatsAppNumbers:
    by_number: dict[str, uuid.UUID]

    @classmethod
    def parse(cls, raw: str) -> "WhatsAppNumbers":
        numbers: dict[str, uuid.UUID] = {}
        stores: set[uuid.UUID] = set()
        for entry in filter(None, (part.strip() for part in raw.split(","))):
            number, sep, store_raw = entry.partition(":")
            if not sep or not number.isdecimal() or not store_raw:
                raise ValueError("invalid WhatsApp number mapping")
            try:
                store = uuid.UUID(store_raw)
            except ValueError:
                raise ValueError("invalid WhatsApp store id") from None
            if number in numbers or store in stores:
                raise ValueError("duplicate WhatsApp number or store")
            numbers[number] = store
            stores.add(store)
        return cls(numbers)

    def store_for(self, phone_number_id: str) -> uuid.UUID | None:
        return self.by_number.get(phone_number_id)

    def number_for(self, store_id: uuid.UUID) -> str | None:
        return next((number for number, store in self.by_number.items() if store == store_id), None)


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
                else:
                    logger.info("ignoring unsupported WhatsApp message type %s", kind)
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


def whatsapp_router(settings: Settings, numbers: WhatsAppNumbers) -> APIRouter:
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

    async def process(request: Request, message: WebhookMessage) -> None:
        store = numbers.store_for(message.store_phone_number_id)
        if store is None:
            logger.warning("unknown WhatsApp phone number id %s", message.store_phone_number_id)
            return
        try:
            await request.app.state.bot_service.handle(
                store, message.customer_phone, message.incoming, queue=True
            )
        except UnknownStore:
            logger.warning("WhatsApp number maps to an unregistered store %s", store)
        except Exception:
            logger.exception("WhatsApp inbound processing failed")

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
        token = settings.WHATSAPP_ACCESS_TOKEN
        if not numbers.by_number or token is None:
            raise HTTPException(status_code=503, detail="WhatsApp sender not configured")
        try:
            body = await request.json()
        except ValueError:
            raise HTTPException(status_code=400, detail="invalid JSON") from None
        if not isinstance(body, dict):
            raise HTTPException(status_code=400, detail="invalid payload")
        for message in parse_webhook(body):
            background.add_task(process, request, message)
        return {"ok": True}

    return router
