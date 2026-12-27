"""One push per burst of messages, not one per message."""

import asyncio
from collections import defaultdict
from datetime import timedelta
from typing import Any
from uuid import UUID

from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.chat.members import member_user_ids
from src.chat.models import ChatChannel, ChatMember, ChatMessage, UserBlock
from src.identity.models import PushDevice, User
from src.notifications.push import PushMessage, get_push_sender
from src.properties.models import Block
from src.shared.jobs import job_handler
from src.shared.models import utc_now

PUSH_JOB = "chat_push"
QUIET = timedelta(seconds=5)
_EVERY = 10  # in a chat that never pauses, still send for every tenth message
_STALE = timedelta(hours=1)
_TITLES = {
    "society": ("Whole society", "पूरी सोसाइटी"),
    "secretaries": ("Secretaries", "सचिव"),
    "staff": ("Staff", "स्टाफ़"),
}


@job_handler(PUSH_JOB)
async def send_chat_push(db: AsyncSession, payload: dict[str, Any]) -> None:
    message = await db.get(ChatMessage, UUID(payload["message_id"]))
    if message is None or message.removed_at is not None:
        return
    if utc_now() - message.created_at > _STALE:
        return
    channel = await db.get_one(ChatChannel, message.channel_id, populate_existing=True)
    if channel.last_seq > message.seq and message.seq % _EVERY:
        return  # a newer message has its own job
    sender = await db.get_one(User, message.sender_user_id)
    skip = {sender.id}
    skip |= set(
        await db.scalars(
            select(ChatMember.user_id).where(
                ChatMember.channel_id == channel.id,
                ChatMember.is_muted | (ChatMember.last_read_seq >= message.seq),
            )
        )
    )
    skip |= set(
        await db.scalars(select(UserBlock.user_id).where(UserBlock.blocked_user_id == sender.id))
    )
    wanted = await member_user_ids(db, channel) - skip
    rows = (
        await db.execute(
            select(PushDevice.fcm_token, User.language)
            .join(User, User.id == PushDevice.user_id)
            .where(PushDevice.user_id.in_(wanted), User.is_active.is_(True))
        )
    ).all()
    if not rows:
        return
    block = await db.get(Block, channel.block_id) if channel.block_id else None
    title_en, title_hi = _TITLES.get(channel.kind, ("", ""))
    if block is not None:
        title_en, title_hi = f"Block {block.name}", f"ब्लॉक {block.name}"
    data = {
        "screen": "chat",
        "society_id": str(channel.society_id),
        "id": str(channel.id),
        "kind": "chat",
    }
    by_language: defaultdict[bool, list[str]] = defaultdict(list)
    for token, language in rows:
        by_language[language == "hi"].append(token)
    messages = []
    for hindi, tokens in by_language.items():
        text = message.body or ("फ़ोटो" if hindi else "Photo")
        body = f"{sender.display_name}: {text}"[:200]
        messages += [
            PushMessage(
                token,
                title_hi if hindi else title_en,
                body,
                data,
                urgent=False,
                tag=str(channel.id),
            )
            for token in tokens
        ]
    # Not tried again after a failure: the message waits in the app, and a second
    # push to hundreds of phones is worse than a missed one.
    result = await asyncio.to_thread(get_push_sender().send, messages)
    if result.rejected:
        await db.execute(delete(PushDevice).where(PushDevice.fcm_token.in_(result.rejected)))
