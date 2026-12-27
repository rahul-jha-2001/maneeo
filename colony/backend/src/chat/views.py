"""Reading groups, messages and reports."""

from collections import defaultdict
from collections.abc import Sequence
from datetime import UTC, datetime
from typing import cast
from uuid import UUID

from sqlalchemy import and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.chat.members import Seat, find_seat, my_seats
from src.chat.models import ChatChannel, ChatMember, ChatMessage, ChatReport, UserBlock
from src.chat.schemas import (
    ChannelKind,
    ChannelOut,
    MessageOut,
    MessagePage,
    ReplyTo,
    ReportOut,
    WhoCanPost,
)
from src.files import service as files
from src.gate.common import user_names
from src.properties.access import Access, user_ids_with
from src.properties.models import Block
from src.requests.models import ServiceRequest
from src.shared.errors import Forbidden
from src.shared.models import utc_now
from src.shared.schemas import PhotoLink

_ALWAYS = datetime(2000, 1, 1, tzinfo=UTC)


async def _blocked(db: AsyncSession, user_id: UUID) -> set[UUID]:
    return set(
        await db.scalars(select(UserBlock.blocked_user_id).where(UserBlock.user_id == user_id))
    )


async def _block_names(db: AsyncSession, channels: Sequence[ChatChannel]) -> dict[UUID, str]:
    ids = {c.block_id for c in channels if c.block_id is not None}
    if not ids:
        return {}
    rows = await db.execute(select(Block.id, Block.name).where(Block.id.in_(ids)))
    return dict(rows.all())


async def list_channels(db: AsyncSession, access: Access) -> list[ChannelOut]:
    seats = await my_seats(db, access)
    channels = [seat.channel for seat in seats]
    ids = [c.id for c in channels]
    states = {
        m.channel_id: m
        for m in await db.scalars(
            select(ChatMember).where(
                ChatMember.user_id == access.user.id, ChatMember.channel_id.in_(ids)
            )
        )
    }
    blocked = await _blocked(db, access.user.id)
    {channel_id: state.last_read_seq for channel_id, state in states.items()}
    unread: dict[UUID, int] = {}
    if seats:
        waiting = [
            and_(
                ChatMessage.channel_id == seat.channel.id,
                ChatMessage.seq
                > (states[seat.channel.id].last_read_seq if seat.channel.id in states else 0),
                ChatMessage.created_at >= (seat.since or _ALWAYS),
            )
            for seat in seats
        ]
        for channel_id, total in await db.execute(
            select(ChatMessage.channel_id, func.count())
            .where(
                or_(*waiting),
                ChatMessage.sender_user_id != access.user.id,
                ChatMessage.sender_user_id.not_in(blocked),
                ChatMessage.removed_at.is_(None),
            )
            .group_by(ChatMessage.channel_id)
        ):
            unread[channel_id] = total
    newest = (
        select(ChatMessage.id)
        .where(
            ChatMessage.channel_id == ChatChannel.id,
            ChatMessage.sender_user_id.not_in(blocked),
            ChatMessage.removed_at.is_(None),
        )
        .order_by(ChatMessage.seq.desc())
        .limit(1)
        .correlate(ChatChannel)
        .scalar_subquery()
    )
    last = {
        m.channel_id: m
        for m in await db.scalars(
            select(ChatMessage)
            .join(ChatChannel, ChatMessage.id == newest)
            .where(ChatChannel.id.in_(ids))
        )
    }
    names = await user_names(db, {m.sender_user_id for m in last.values()})
    blocks = await _block_names(db, channels)
    outs = []
    for seat in seats:
        channel, state, message = (
            seat.channel,
            states.get(seat.channel.id),
            last.get(seat.channel.id),
        )
        if message is not None and seat.since is not None and message.created_at < seat.since:
            message = None
        outs.append(
            ChannelOut(
                id=channel.id,
                kind=cast(ChannelKind, channel.kind),
                block=blocks.get(channel.block_id) if channel.block_id else None,
                who_can_post=cast(WhoCanPost, channel.who_can_post),
                can_post=why_not_post(seat, state) is None,
                silenced_until=silenced_until(state),
                is_moderator=seat.is_moderator,
                is_muted=state.is_muted if state else False,
                unread=unread.get(channel.id, 0),
                last_text=message.body if message else None,
                last_sender=names.get(message.sender_user_id) if message else None,
                last_at=message.created_at if message else None,
            )
        )
    return outs


def silenced_until(state: ChatMember | None) -> datetime | None:
    until = state.silenced_until if state else None
    return until if until is not None and until > utc_now() else None


def why_not_post(seat: Seat, state: ChatMember | None) -> str | None:
    if seat.is_moderator:
        return None
    if silenced_until(state) is not None:
        return "silenced"
    return "moderators_only" if seat.channel.who_can_post == "moderators" else None


async def list_messages(
    db: AsyncSession, access: Access, channel_id: UUID, *, before: int | None, limit: int
) -> MessagePage:
    seat = await find_seat(db, access, channel_id)
    query = select(ChatMessage).where(ChatMessage.channel_id == channel_id)
    if seat.since is not None:
        query = query.where(ChatMessage.created_at >= seat.since)
    if before is not None:
        query = query.where(ChatMessage.seq < before)
    rows = (await db.scalars(query.order_by(ChatMessage.seq.desc()).limit(limit + 1))).all()
    page = rows[:limit]
    return MessagePage(
        items=await message_outs(db, access, seat, page[::-1]),
        older=page[-1].seq if len(rows) > limit else None,
    )


async def message_outs(
    db: AsyncSession, access: Access, seat: Seat, messages: Sequence[ChatMessage]
) -> list[MessageOut]:
    blocked = await _blocked(db, access.user.id)
    answered = {
        m.id: m
        for m in await db.scalars(
            select(ChatMessage).where(
                ChatMessage.id.in_({m.reply_to_id for m in messages if m.reply_to_id})
            )
        )
        # The quoted words may be older than what this person may read.
        if seat.since is None or m.created_at >= seat.since
    }
    names = await user_names(db, {m.sender_user_id for m in [*messages, *answered.values()]})
    office = await user_ids_with(db, access.society.id, "people")
    shown = [m for m in messages if m.removed_at is None and m.sender_user_id not in blocked]
    links = await files.file_links(
        db, society_id=access.society.id, file_ids={m.file_id for m in shown if m.file_id}
    )
    numbers = dict(
        (
            await db.execute(
                select(ServiceRequest.id, ServiceRequest.number).where(
                    ServiceRequest.id.in_(
                        {m.service_request_id for m in shown if m.service_request_id}
                    )
                )
            )
        ).all()
    )
    visible = {m.id for m in shown}

    def quote(message: ChatMessage) -> ReplyTo | None:
        first = answered.get(message.reply_to_id) if message.reply_to_id else None
        if first is None:
            return None
        silent = first.removed_at is not None or first.sender_user_id in blocked
        return ReplyTo(
            id=first.id,
            sender=names.get(first.sender_user_id, ""),
            text=None if silent else first.body,
        )

    outs = []
    for m in messages:
        show = m.id in visible
        link = links.get(m.file_id) if show and m.file_id else None
        outs.append(
            MessageOut(
                id=m.id,
                seq=m.seq,
                sender_id=m.sender_user_id,
                sender=names.get(m.sender_user_id, ""),
                sender_is_office=m.sender_user_id in office,
                is_mine=m.sender_user_id == access.user.id,
                body=m.body if show else None,
                photo=PhotoLink(id=m.file_id, url=link) if m.file_id and link else None,
                reply_to=quote(m) if show else None,
                request_number=numbers.get(m.service_request_id)
                if show and m.service_request_id
                else None,
                is_removed=m.removed_at is not None,
                is_hidden=m.removed_at is None and m.sender_user_id in blocked,
                created_at=m.created_at,
            )
        )
    return outs


async def list_reports(db: AsyncSession, access: Access) -> list[ReportOut]:
    """Open reports in the groups this person looks after, oldest first."""
    seats = {s.channel.id: s.channel for s in await my_seats(db, access) if s.is_moderator}
    if not seats:
        raise Forbidden("not_allowed", "Only the office can do this")
    rows = (
        await db.execute(
            select(ChatReport.reason, ChatMessage)
            .join(ChatMessage, ChatMessage.id == ChatReport.message_id)
            .where(ChatReport.resolved_at.is_(None), ChatMessage.channel_id.in_(seats))
            .order_by(ChatReport.created_at)
            .limit(500)
        )
    ).all()
    reasons: defaultdict[UUID, list[str]] = defaultdict(list)
    messages: dict[UUID, ChatMessage] = {}
    for reason, message in rows:
        messages[message.id] = message
        reasons[message.id].append(reason)
    names = await user_names(db, {m.sender_user_id for m in messages.values()})
    blocks = await _block_names(db, list(seats.values()))
    links = await files.file_links(
        db,
        society_id=access.society.id,
        file_ids={m.file_id for m in messages.values() if m.file_id},
    )
    outs = []
    for m in messages.values():
        channel = seats[m.channel_id]
        link = links.get(m.file_id) if m.file_id else None
        outs.append(
            ReportOut(
                message_id=m.id,
                channel_id=channel.id,
                kind=cast(ChannelKind, channel.kind),
                block=blocks.get(channel.block_id) if channel.block_id else None,
                sender_id=m.sender_user_id,
                sender=names.get(m.sender_user_id, ""),
                body=m.body,
                photo=PhotoLink(id=m.file_id, url=link) if m.file_id and link else None,
                sent_at=m.created_at,
                reasons=reasons[m.id],
            )
        )
    return outs
