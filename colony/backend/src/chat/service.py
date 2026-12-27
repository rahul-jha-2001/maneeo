"""Posting and looking after groups. Each change commits."""

from datetime import timedelta
from typing import Any
from uuid import UUID

from sqlalchemy import delete, func, select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.chat.jobs import PUSH_JOB, QUIET
from src.chat.members import find_message, find_seat, member_user_ids, my_seats, require_moderator
from src.chat.models import ChatChannel, ChatMember, ChatMessage, ChatReport, UserBlock
from src.chat.schemas import BlockedUser, ChannelPatch, MessageIn, MessageOut
from src.chat.views import message_outs, why_not_post
from src.files import service as files
from src.identity.models import User
from src.properties.access import Access
from src.properties.common import audit
from src.requests.models import ServiceRequest
from src.shared.errors import Conflict, Forbidden, NotFound, TooManyRequests, Unprocessable
from src.shared.jobs import enqueue
from src.shared.models import utc_now

_PER_MINUTE = 20


async def _saved_before(
    db: AsyncSession, access: Access, channel_id: UUID, message_id: UUID
) -> ChatMessage | None:
    saved = await db.get(ChatMessage, message_id)
    if saved is not None and (
        saved.channel_id != channel_id or saved.sender_user_id != access.user.id
    ):
        raise Conflict("id_taken", "This id is already used")
    return saved


async def post(db: AsyncSession, access: Access, channel_id: UUID, body: MessageIn) -> MessageOut:
    seat = await find_seat(db, access, channel_id)
    if saved := await _saved_before(db, access, channel_id, body.id):
        return (await message_outs(db, access, seat, [saved]))[0]
    if body.body is None and body.photo_id is None:
        raise Unprocessable("empty_message", "Write something or add a photo")
    reason = why_not_post(seat, await db.get(ChatMember, (channel_id, access.user.id)))
    if reason is not None:
        raise Forbidden(reason, "You cannot post in this group now")
    recent = await db.scalar(
        select(func.count())
        .select_from(ChatMessage)
        .where(
            ChatMessage.sender_user_id == access.user.id,
            ChatMessage.created_at > utc_now() - timedelta(minutes=1),
        )
    )
    if (recent or 0) >= _PER_MINUTE:
        raise TooManyRequests("slow_down", "Too many messages. Wait a minute")
    if body.photo_id is not None:
        await files.require_files(
            db,
            society_id=access.society.id,
            file_ids=[body.photo_id],
            purpose="chat",
            user_id=access.user.id,
        )
    if body.reply_to_id is not None:
        first_seat, _ = await find_message(db, access, body.reply_to_id)
        if first_seat.channel.id != channel_id:
            raise NotFound("message_not_found", "Message not found")
    message = ChatMessage(
        id=body.id,
        society_id=access.society.id,
        channel_id=channel_id,
        sender_user_id=access.user.id,
        body=body.body,
        file_id=body.photo_id,
        reply_to_id=body.reply_to_id,
    )
    try:
        async with db.begin_nested():
            # The row lock hands out numbers one at a time, in the order they are saved.
            seq = await db.scalar(
                update(ChatChannel)
                .where(ChatChannel.id == channel_id)
                .values(last_seq=ChatChannel.last_seq + 1)
                .returning(ChatChannel.last_seq)
                .execution_options(synchronize_session=False)
            )
            message.seq = seq or 0
            message.created_at = utc_now()
            db.add(message)
            await db.flush()
    except IntegrityError:
        # The same message arrived again while the first one was being saved.
        if saved := await _saved_before(db, access, channel_id, body.id):
            return (await message_outs(db, access, seat, [saved]))[0]
        raise
    enqueue(db, PUSH_JOB, {"message_id": str(message.id)}, run_after=utc_now() + QUIET)
    await db.commit()
    return (await message_outs(db, access, seat, [message]))[0]


async def _set_state(db: AsyncSession, channel_id: UUID, user_id: UUID, **values: Any) -> None:
    row = insert(ChatMember).values(channel_id=channel_id, user_id=user_id, **values)
    await db.execute(
        row.on_conflict_do_update(
            index_elements=[ChatMember.channel_id, ChatMember.user_id], set_=values
        )
    )


async def mark_read(db: AsyncSession, access: Access, channel_id: UUID, seq: int) -> None:
    seat = await find_seat(db, access, channel_id)
    row = insert(ChatMember).values(
        channel_id=channel_id,
        user_id=access.user.id,
        last_read_seq=min(seq, seat.channel.last_seq),
    )
    await db.execute(
        row.on_conflict_do_update(
            index_elements=[ChatMember.channel_id, ChatMember.user_id],
            set_={
                "last_read_seq": func.greatest(ChatMember.last_read_seq, row.excluded.last_read_seq)
            },
        )
    )
    await db.commit()


async def set_muted(db: AsyncSession, access: Access, channel_id: UUID, muted: bool) -> None:
    await find_seat(db, access, channel_id)
    await _set_state(db, channel_id, access.user.id, is_muted=muted)
    await db.commit()


async def change_channel(
    db: AsyncSession, access: Access, channel_id: UUID, body: ChannelPatch
) -> None:
    seat = await find_seat(db, access, channel_id)
    require_moderator(seat)
    seat.channel.who_can_post = body.who_can_post
    audit(db, access, "chat.rules_changed", "chat_channel", channel_id, who=body.who_can_post)
    await db.commit()


async def silence(
    db: AsyncSession, access: Access, channel_id: UUID, user_id: UUID, hours: int
) -> None:
    seat = await find_seat(db, access, channel_id)
    require_moderator(seat)
    if user_id not in await member_user_ids(db, seat.channel):
        raise NotFound("member_not_found", "This person is not in the group")
    until = utc_now() + timedelta(hours=hours) if hours else None
    await _set_state(db, channel_id, user_id, silenced_until=until)
    audit(
        db, access, "chat.silenced", "chat_channel", channel_id, user_id=str(user_id), hours=hours
    )
    await db.commit()


def _close_reports(message_id: UUID, user_id: UUID, resolution: str) -> Any:
    return (
        update(ChatReport)
        .where(ChatReport.message_id == message_id, ChatReport.resolved_at.is_(None))
        .values(resolution=resolution, resolved_by_user_id=user_id, resolved_at=utc_now())
    )


async def remove(db: AsyncSession, access: Access, message_id: UUID) -> None:
    """People remove their own messages; a moderator removes anyone's."""
    seat, message = await find_message(db, access, message_id, lock=True)
    own = message.sender_user_id == access.user.id
    if not own:
        require_moderator(seat)
    if message.removed_at is None:
        message.removed_at = utc_now()
        message.removed_by_user_id = access.user.id
        if not own:
            audit(db, access, "chat.message_removed", "chat_message", message.id)
    await db.execute(_close_reports(message.id, access.user.id, "removed"))
    await db.commit()


async def report(db: AsyncSession, access: Access, message_id: UUID, reason: str) -> None:
    _, message = await find_message(db, access, message_id)
    if message.sender_user_id == access.user.id:
        raise Unprocessable("own_message", "You can remove your own message instead")
    await db.execute(
        insert(ChatReport)
        .values(message_id=message.id, reported_by_user_id=access.user.id, reason=reason)
        .on_conflict_do_nothing()
    )
    await db.commit()


async def resolve(db: AsyncSession, access: Access, message_id: UUID, resolution: str) -> None:
    if resolution == "removed":
        await remove(db, access, message_id)
        return
    seat, message = await find_message(db, access, message_id)
    require_moderator(seat)
    audit(db, access, "chat.report_kept", "chat_message", message.id)
    await db.execute(_close_reports(message.id, access.user.id, "kept"))
    await db.commit()


async def link_request(
    db: AsyncSession, access: Access, message_id: UUID, request_id: UUID
) -> None:
    """Show the group that this message became a request."""
    _, message = await find_message(db, access, message_id, lock=True)
    request = await db.scalar(
        select(ServiceRequest.id).where(
            ServiceRequest.id == request_id,
            ServiceRequest.society_id == access.society.id,
            ServiceRequest.raised_by_user_id == access.user.id,
        )
    )
    if request is None:
        raise NotFound("request_not_found", "Request not found")
    if message.service_request_id not in (None, request_id):
        raise Conflict("already_a_request", "Someone already made a request from this message")
    message.service_request_id = request_id
    await db.commit()


async def block_user(db: AsyncSession, access: Access, user_id: UUID) -> None:
    if user_id == access.user.id:
        raise Unprocessable("own_account", "You cannot block yourself")
    mine = [seat.channel.id for seat in await my_seats(db, access)]
    wrote_here = select(ChatMessage.id).where(
        ChatMessage.channel_id.in_(mine), ChatMessage.sender_user_id == user_id
    )
    if await db.scalar(wrote_here.limit(1)) is None:
        raise NotFound("member_not_found", "This person is not in your groups")
    await db.execute(
        insert(UserBlock)
        .values(user_id=access.user.id, blocked_user_id=user_id, created_at=utc_now())
        .on_conflict_do_nothing()
    )
    await db.commit()


async def list_blocked(db: AsyncSession, user_id: UUID) -> list[BlockedUser]:
    rows = await db.execute(
        select(User.id, User.display_name)
        .join(UserBlock, UserBlock.blocked_user_id == User.id)
        .where(UserBlock.user_id == user_id)
        .order_by(User.display_name)
    )
    return [BlockedUser(user_id=i, name=name) for i, name in rows]


async def unblock_user(db: AsyncSession, user_id: UUID, blocked_user_id: UUID) -> None:
    await db.execute(
        delete(UserBlock).where(
            UserBlock.user_id == user_id, UserBlock.blocked_user_id == blocked_user_id
        )
    )
    await db.commit()
