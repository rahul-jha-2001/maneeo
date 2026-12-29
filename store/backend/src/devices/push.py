"""Push notifications to the phones of a store's order managers."""

import asyncio
import logging
import uuid
from dataclasses import dataclass
from typing import Protocol

from sqlalchemy import delete, select
from sqlalchemy.orm import selectinload

from src.devices.models import DevicePushToken
from src.identity.firebase import ensure_firebase_app
from src.orders.models import Order
from src.shared.database import async_session_factory
from src.stores.dependencies import ALL_PERMISSIONS
from src.stores.models import Role, StoreMembership

logger = logging.getLogger(__name__)

ORDER_MANAGE = "orders.manage"


@dataclass(frozen=True)
class PushMessage:
    token: str
    title: str
    body: str
    data: dict[str, str]


@dataclass(frozen=True)
class SendResult:
    rejected: list[str]  # tokens FCM reported unregistered or invalid
    failed: int  # messages that did not succeed, for any reason


class PushSender(Protocol):
    def send(self, messages: list[PushMessage]) -> SendResult:
        """Send every message; report the rejected tokens and the failure count."""
        ...


class FirebasePushSender:
    def send(self, messages: list[PushMessage]) -> SendResult:
        if not messages:
            return SendResult(rejected=[], failed=0)
        ensure_firebase_app()
        from firebase_admin import messaging
        from firebase_admin.exceptions import InvalidArgumentError

        fcm_messages = [
            messaging.Message(
                token=m.token,
                notification=messaging.Notification(title=m.title, body=m.body),
                data=m.data,
                android=messaging.AndroidConfig(priority="high"),
            )
            for m in messages
        ]
        response = messaging.send_each(fcm_messages)
        rejected: list[str] = []
        failed = 0
        for message, result in zip(messages, response.responses, strict=True):
            if result.success:
                continue
            failed += 1
            # The error type only: messages can carry the token.
            logger.warning("push.send_failed error=%s", type(result.exception).__name__)
            if isinstance(
                result.exception,
                messaging.UnregisteredError
                | messaging.SenderIdMismatchError
                | InvalidArgumentError,
            ):
                rejected.append(message.token)
        return SendResult(rejected=rejected, failed=failed)


_default_sender: PushSender | None = None


def get_push_sender() -> PushSender:
    global _default_sender
    if _default_sender is None:
        _default_sender = FirebasePushSender()
    return _default_sender


def _money(paise: int) -> str:
    rupees, rest = divmod(paise, 100)
    return f"₹{rupees}" if rest == 0 else f"₹{rupees}.{rest:02d}"


# New-order push text per app language: (title with {number}, pickup, delivery).
# Matches the app's own strings. Odia is English until its translation ships.
_NEW_ORDER_TEXT: dict[str, tuple[str, str, str]] = {
    "en": ("New order #{number}", "Pickup", "Delivery"),
    "hi": ("नया ऑर्डर #{number}", "दुकान से लेना", "डिलीवरी"),
}


def new_order_text(
    language: str, *, number: int, total_paise: int, fulfilment: str
) -> tuple[str, str]:
    """Title and body of the new-order push in ``language`` (English if unknown)."""
    title, pickup, delivery = _NEW_ORDER_TEXT.get(language, _NEW_ORDER_TEXT["en"])
    kind = delivery if fulfilment == "delivery" else pickup
    return title.format(number=number), f"{_money(total_paise)} · {kind}"


def _can_manage_orders(membership: StoreMembership) -> bool:
    if membership.membership_type == "owner":
        return ORDER_MANAGE in ALL_PERMISSIONS
    return any(p.code == ORDER_MANAGE for role in membership.roles for p in role.permissions)


async def notify_new_order(order_id: uuid.UUID, sender: PushSender) -> None:
    """Push a placed order to the store's order managers. Never raises."""
    try:
        async with async_session_factory() as db:
            order = await db.get(Order, order_id)
            if order is None:
                return
            memberships = (
                await db.scalars(
                    select(StoreMembership)
                    .options(selectinload(StoreMembership.roles).selectinload(Role.permissions))
                    .where(
                        StoreMembership.store_id == order.store_id,
                        StoreMembership.status == "active",
                    )
                )
            ).all()
            user_ids = [m.user_id for m in memberships if _can_manage_orders(m)]
            if not user_ids:
                return
            rows = (
                await db.execute(
                    select(DevicePushToken.fcm_token, DevicePushToken.language).where(
                        DevicePushToken.store_id == order.store_id,
                        DevicePushToken.user_id.in_(user_ids),
                    )
                )
            ).all()
            # One message per token, even if a token somehow sits on two rows.
            languages = dict(rows)
            if not languages:
                return

            data = {
                "type": "order_placed",
                "order_id": str(order.id),
                "number": str(order.number),
            }
            messages = []
            for token, language in languages.items():
                title, body = new_order_text(
                    language,
                    number=order.number,
                    total_paise=order.placed_total_paise,
                    fulfilment=order.fulfilment,
                )
                messages.append(PushMessage(token=token, title=title, body=body, data=data))

            result = await asyncio.to_thread(sender.send, messages)
            pruned = 0
            if result.rejected:
                deleted = await db.execute(
                    delete(DevicePushToken).where(
                        DevicePushToken.store_id == order.store_id,
                        DevicePushToken.fcm_token.in_(result.rejected),
                    )
                )
                await db.commit()
                pruned = deleted.rowcount  # type: ignore[attr-defined]
            logger.info(
                "push.new_order_sent order_id=%s sent=%d failed=%d pruned=%d",
                order.id,
                len(messages),
                result.failed,
                pruned,
            )
    except Exception as err:
        logger.error("push.new_order_failed order_id=%s error=%s", order_id, type(err).__name__)


# WhatsApp-connected push text per app language: (title, body with {phone}).
_WHATSAPP_CONNECTED_TEXT: dict[str, tuple[str, str]] = {
    "en": ("WhatsApp connected", "{phone} is now connected to Maneeo."),
    "hi": ("WhatsApp जुड़ गया", "{phone} अब Maneeo से जुड़ गया है।"),
}


def whatsapp_connected_text(language: str, *, phone: str) -> tuple[str, str]:
    """Title and body of the WhatsApp-connected push in ``language`` (English if unknown)."""
    title, body = _WHATSAPP_CONNECTED_TEXT.get(language, _WHATSAPP_CONNECTED_TEXT["en"])
    return title, body.format(phone=phone)


async def notify_whatsapp_connected(
    store_id: uuid.UUID, user_id: uuid.UUID, phone: str, sender: PushSender
) -> None:
    """Tell the owner who connected WhatsApp, on their phones, that it is live. Never raises.

    The owner is usually still in Meta's browser tabs when setup finishes, so this is
    how they learn it worked and get back to the app.
    """
    try:
        async with async_session_factory() as db:
            rows = (
                await db.execute(
                    select(DevicePushToken.fcm_token, DevicePushToken.language).where(
                        DevicePushToken.store_id == store_id,
                        DevicePushToken.user_id == user_id,
                    )
                )
            ).all()
            languages = dict(rows)
            if not languages:
                return
            data = {"type": "whatsapp_connected", "store_id": str(store_id)}
            messages = []
            for push_token, language in languages.items():
                title, body = whatsapp_connected_text(language, phone=phone)
                messages.append(PushMessage(token=push_token, title=title, body=body, data=data))
            result = await asyncio.to_thread(sender.send, messages)
            if result.rejected:
                await db.execute(
                    delete(DevicePushToken).where(
                        DevicePushToken.store_id == store_id,
                        DevicePushToken.fcm_token.in_(result.rejected),
                    )
                )
                await db.commit()
            logger.info(
                "push.whatsapp_connected_sent store_id=%s sent=%d failed=%d",
                store_id,
                len(messages),
                result.failed,
            )
    except Exception as err:
        logger.error(
            "push.whatsapp_connected_failed store_id=%s error=%s", store_id, type(err).__name__
        )
