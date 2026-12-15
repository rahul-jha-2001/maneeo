"""Send queued replies and status messages in each conversation's order."""

import asyncio
import logging
from datetime import UTC, datetime, timedelta

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.bot.agent.messages import Text, decode
from src.bot.models import BotChatMessage, BotConversation
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.provisioning import token
from src.bot.whatsapp.client import CloudApiClient, CloudApiError, to_cloud_payload

logger = logging.getLogger(__name__)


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

    async def run_once(self) -> int:

        sent = 0
        async with self._sessionmaker() as db, db.begin():
            rows = (
                await db.execute(
                    select(BotChatMessage, BotConversation.customer_phone)
                    .join(BotConversation, BotConversation.id == BotChatMessage.conversation_id)
                    .where(
                        BotChatMessage.direction == "out",
                        BotChatMessage.send_status == "pending",
                        BotChatMessage.whatsapp_connection_id.is_not(None),
                    )
                    .order_by(BotChatMessage.created_at, BotChatMessage.id)
                    .limit(50)
                    .with_for_update(of=BotChatMessage, skip_locked=True)
                )
            ).all()
            held_back: set[object] = set()
            last_inbound: dict[object, datetime | None] = {}
            for row, customer_phone in rows:
                if row.conversation_id in held_back:
                    continue
                route = await db.get(Connection, row.whatsapp_connection_id)
                if not route or route.status != "active":
                    continue
                if row.conversation_id not in last_inbound:
                    last_inbound[row.conversation_id] = await db.scalar(
                        select(func.max(BotChatMessage.created_at)).where(
                            BotChatMessage.conversation_id == row.conversation_id,
                            BotChatMessage.direction == "in",
                        )
                    )
                last_message = last_inbound[row.conversation_id]
                if last_message is None or datetime.now(UTC) - last_message >= timedelta(hours=24):
                    row.send_status = "failed"
                    logger.warning("WhatsApp window closed for message %s", row.id)
                    continue
                message = decode(row.payload) if row.payload else Text(row.body)
                try:
                    wamid = await self._client.send(
                        route.meta_phone_number_id,
                        to_cloud_payload(customer_phone, message),
                        token=await token(db, route.credential_ref, route.store_id),
                    )
                except CloudApiError as exc:
                    logger.warning("WhatsApp send failed for message %s: %s", row.id, exc)
                    if not exc.retryable:
                        row.send_status = "failed"
                    held_back.add(row.conversation_id)
                    continue
                row.whatsapp_message_id = wamid
                row.send_status = "sent"
                sent += 1
        return sent

    async def run_forever(self) -> None:
        while True:
            await asyncio.sleep(self._interval)
            try:
                await self.run_once()
            except Exception:
                logger.exception("WhatsApp sender tick failed")
