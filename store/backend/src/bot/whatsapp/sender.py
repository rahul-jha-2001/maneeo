"""Send queued replies and status messages in each conversation's order."""

import asyncio
import contextlib
import logging
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

from sqlalchemy import func, literal, select, text, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.bot.agent.messages import Text, decode
from src.bot.models import BotChatMessage, BotConversation
from src.bot.onboarding.meta_client import ACTIONS
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.provisioning import fail_pending, token
from src.bot.whatsapp.client import CloudApiClient, CloudApiError, to_cloud_payload

logger = logging.getLogger(__name__)


@dataclass
class _Chat:
    """What every reply of one conversation shares, read once per batch: each lookup
    is a database round trip, about 50 ms from the VPS."""

    phone: str
    last_in: datetime | None
    secret: str | None = None


class WhatsAppSender:
    def __init__(
        self,
        sessionmaker: async_sessionmaker[AsyncSession],
        client: CloudApiClient,
        interval: float = 2.0,
    ) -> None:
        self._sessionmaker = sessionmaker
        self._client = client

        self._interval = interval
        self._wake = asyncio.Event()

    def wake(self) -> None:
        """Run a pass now rather than at the next poll (replies were just queued)."""
        self._wake.set()

    async def run_once(self) -> int:
        msg = BotChatMessage
        async with self._sessionmaker() as db, db.begin():
            await db.execute(
                update(msg)
                .where(
                    msg.send_status == "pending",
                    msg.direction == "out",
                    msg.whatsapp_connection_id == Connection.id,
                    Connection.status != "active",
                )
                .values(
                    send_status="failed", failure_reason=literal("connection_") + Connection.status
                )
            )
            batch = (
                await db.execute(
                    select(msg.id, Connection.id, msg.conversation_id)
                    .join(Connection, Connection.id == msg.whatsapp_connection_id)
                    .where(
                        Connection.status == "active",
                        msg.direction == "out",
                        msg.send_status == "pending",
                    )
                    .order_by(msg.created_at, msg.id)
                    .limit(50)
                )
            ).all()
        sent = 0
        blocked = set()
        chats: dict[tuple[uuid.UUID, uuid.UUID], _Chat] = {}
        for mid, cid, chat in batch:
            if chat in blocked:
                continue
            result = await self._send(mid, cid, chats)
            if result is None:
                blocked.add(chat)
            elif result:
                sent += 1
        return sent

    async def _send(
        self, mid: uuid.UUID, cid: uuid.UUID, chats: dict[tuple[uuid.UUID, uuid.UUID], _Chat]
    ) -> bool | None:
        # The batch is a list of candidates. Claim each only after locking its route.
        msg = BotChatMessage
        async with self._sessionmaker() as db, db.begin():
            # Only one sender may need to upgrade its shared route lock after
            # a rejection. Other workers skip this route instead of deadlocking.
            if not await db.scalar(
                text("SELECT pg_try_advisory_xact_lock(hashtextextended(:route, 1))"),
                {"route": str(cid)},
            ):
                return None
            route = await db.get(Connection, cid, with_for_update={"read": True})
            if not route:
                return None
            row = await db.scalar(
                select(msg)
                .where(
                    msg.id == mid, msg.whatsapp_connection_id == cid, msg.send_status == "pending"
                )
                .with_for_update(of=msg, skip_locked=True)
            )
            if not row:
                return None
            if route.status != "active":
                row.send_status = "failed"
                row.failure_reason = "connection_" + route.status
                return False
            # Later replies of the same chat and number in this pass reuse these.
            key = (row.conversation_id, cid)
            chat = chats.get(key)
            if chat is None:
                last = await db.scalar(
                    select(func.max(msg.created_at)).where(
                        msg.conversation_id == row.conversation_id,
                        msg.whatsapp_connection_id == cid,
                        msg.direction == "in",
                    )
                )
                phone = await db.scalar(
                    select(BotConversation.customer_phone).where(
                        BotConversation.id == row.conversation_id
                    )
                )
                assert phone
                chat = chats[key] = _Chat(phone, last)
            if not chat.last_in or datetime.now(UTC) - chat.last_in >= timedelta(hours=24):
                row.send_status = "failed"
                row.failure_reason = "outside_24h_window"
                return False
            phone = chat.phone
            message = decode(row.payload) if row.payload else Text(row.body)
            try:
                if chat.secret is None:
                    chat.secret = await token(db, route.credential_ref, route.store_id)
                secret = chat.secret
                row.whatsapp_message_id = await self._client.send(
                    route.meta_phone_number_id, to_cloud_payload(phone, message), token=secret
                )
            except ValueError:
                route.status = "needs_attention"
                route.last_error_code = "credential_error"
                row.failure_reason = "credential_error"
            except CloudApiError as exc:
                logger.warning("WhatsApp send failed for message %s: %s", row.id, exc)
                action = ACTIONS.get(exc.code) if exc.code is not None else None
                if action in ("reauthorize", "add_payment_method", "open_business_app"):
                    route.status = "needs_attention"
                    route.last_error_code = str(exc.code)
                elif exc.retryable and not action:
                    return None
                row.failure_reason = action or "send_failed"
            else:
                row.send_status = "sent"
                return True
            row.send_status = "failed"
            if route.status != "active":
                await db.flush()
                await fail_pending(db, route)
            return False

    async def run_forever(self) -> None:
        while True:
            # A wake that lands during a pass is kept, so its replies get the next one.
            with contextlib.suppress(TimeoutError):
                await asyncio.wait_for(self._wake.wait(), self._interval)
            self._wake.clear()
            try:
                await self.run_once()
            except Exception:
                logger.exception("WhatsApp sender tick failed")
