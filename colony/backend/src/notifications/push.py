"""Sends push notifications through Firebase Cloud Messaging."""

import time
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import timedelta
from typing import Protocol

from firebase_admin import messaging

from src.identity.firebase import ensure_firebase_app
from src.shared.logging import get_logger

URGENT_SECONDS = 60
_BATCH = 500

events = get_logger(__name__)


class PushFailed(Exception):
    pass


@dataclass(frozen=True)
class PushMessage:
    token: str
    title: str
    body: str
    data: Mapping[str, str]
    urgent: bool
    loud: bool = False
    tag: str | None = None  # a newer push with the same tag replaces the older one


@dataclass(frozen=True)
class SendResult:
    rejected: list[str]  # tokens FCM reported unregistered
    sent: int
    failed: int  # other failures, worth another try


class PushSender(Protocol):
    def send(self, messages: list[PushMessage]) -> SendResult:
        """Blocking; call it in a thread."""
        ...


def build_fcm_message(message: PushMessage) -> messaging.Message:
    android = messaging.AndroidConfig(
        notification=messaging.AndroidNotification(
            channel_id="chat" if message.tag else "general", tag=message.tag
        )
    )
    apns = None
    if message.tag:
        apns = messaging.APNSConfig(
            headers={"apns-collapse-id": message.tag},
            payload=messaging.APNSPayload(aps=messaging.Aps(thread_id=message.tag)),
        )
    if message.urgent:
        android = messaging.AndroidConfig(
            priority="high",
            ttl=timedelta(seconds=URGENT_SECONDS),
            notification=messaging.AndroidNotification(channel_id="visitors"),
        )
        apns = messaging.APNSConfig(
            headers={
                "apns-priority": "10",
                "apns-expiration": str(int(time.time()) + URGENT_SECONDS),
            },
            payload=messaging.APNSPayload(
                aps=messaging.Aps(
                    sound="default", custom_data={"interruption-level": "time-sensitive"}
                )
            ),
        )
    elif message.loud:
        android = messaging.AndroidConfig(
            priority="high",
            notification=messaging.AndroidNotification(channel_id="urgent_notices"),
        )
        apns = messaging.APNSConfig(
            headers={"apns-priority": "10"},
            payload=messaging.APNSPayload(aps=messaging.Aps(sound="default")),
        )
    return messaging.Message(
        token=message.token,
        notification=messaging.Notification(title=message.title, body=message.body),
        data=dict(message.data),
        android=android,
        apns=apns,
    )


class FirebasePushSender:
    def send(self, messages: list[PushMessage]) -> SendResult:
        ensure_firebase_app()
        rejected: list[str] = []
        sent = failed = 0
        for start in range(0, len(messages), _BATCH):
            batch = messages[start : start + _BATCH]
            response = messaging.send_each([build_fcm_message(m) for m in batch])
            for message, result in zip(batch, response.responses, strict=True):
                if result.success:
                    sent += 1
                elif isinstance(result.exception, messaging.UnregisteredError):
                    rejected.append(message.token)
                else:
                    failed += 1
                    events.warning("push.send_failed", error=type(result.exception).__name__)
        return SendResult(rejected=rejected, sent=sent, failed=failed)


_sender: PushSender | None = None


def get_push_sender() -> PushSender:
    global _sender
    if _sender is None:
        _sender = FirebasePushSender()
    return _sender


def set_push_sender(sender: PushSender | None) -> None:
    global _sender
    _sender = sender
