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
            tokens = (
                await db.scalars(
                    select(DevicePushToken.fcm_token)
                    .distinct()
                    .where(
                        DevicePushToken.store_id == order.store_id,
                        DevicePushToken.user_id.in_(user_ids),
                    )
                )
            ).all()
            if not tokens:
                return

            title = f"Naya order #{order.number}"
            body = (
                f"{_money(order.placed_total_paise)} · "
                f"{'Delivery' if order.fulfilment == 'delivery' else 'Pickup'}"
            )
            data = {
                "type": "order_placed",
                "order_id": str(order.id),
                "number": str(order.number),
            }
            messages = [PushMessage(token=t, title=title, body=body, data=data) for t in tokens]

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
