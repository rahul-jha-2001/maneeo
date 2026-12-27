"""Who is in which group. It is worked out from today's flats and roles each time, so a
person who moves out or changes job is out of the group at that moment."""

from dataclasses import dataclass
from datetime import datetime, time
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.chat.models import ChatChannel, ChatMessage
from src.properties.access import Access
from src.properties.models import Block, Flat, Membership, Occupancy
from src.shared.errors import Forbidden, NotFound

_OFFICE = ("admin", "manager")
_STAFF = ("admin", "manager", "treasurer", "worker", "guard")


@dataclass(frozen=True)
class Seat:
    """My place in one group."""

    channel: ChatChannel
    is_moderator: bool
    since: datetime | None
    """Nothing older is shown: a new tenant must not read what was said before them."""


async def _ensure_channels(db: AsyncSession, society_id: UUID) -> None:
    blocks = set(await db.scalars(select(Block.id).where(Block.society_id == society_id)))
    have = {
        (kind, block_id)
        for kind, block_id in await db.execute(
            select(ChatChannel.kind, ChatChannel.block_id).where(
                ChatChannel.society_id == society_id
            )
        )
    }
    want: set[tuple[str, UUID | None]] = {("block", block_id) for block_id in blocks}
    want |= {("society", None), ("secretaries", None), ("staff", None)}
    missing = [
        {"society_id": society_id, "kind": kind, "block_id": block_id}
        for kind, block_id in want - have
    ]
    if missing:
        await db.execute(insert(ChatChannel).values(missing).on_conflict_do_nothing())
        await db.commit()


async def my_seats(db: AsyncSession, access: Access) -> list[Seat]:
    if not (access.is_office or access.memberships or access.occupancies):
        return []  # the builder's viewer only reads the dashboard
    await _ensure_channels(db, access.society.id)
    zone = ZoneInfo(access.society.timezone)
    block_of = dict(
        (await db.execute(select(Flat.id, Flat.block_id).where(Flat.id.in_(access.flat_ids)))).all()
    )
    moved_in: dict[UUID, datetime] = {}
    for stay in access.occupancies:
        start = datetime.combine(stay.starts_on, time.min, zone)
        block_id = block_of[stay.flat_id]
        moved_in[block_id] = min(start, moved_in.get(block_id, start))
    channels = await db.scalars(
        select(ChatChannel)
        .outerjoin(Block, Block.id == ChatChannel.block_id)
        .where(ChatChannel.society_id == access.society.id)
        .order_by(ChatChannel.kind != "society", Block.sort_order, Block.name, ChatChannel.kind)
    )
    seats = []
    for channel in channels:
        works_here, since = access.is_office, None
        if channel.kind == "society":
            works_here = works_here or bool(access.memberships)
            since = min(moved_in.values(), default=None)
        elif channel.kind == "block" and channel.block_id is not None:
            works_here = works_here or channel.block_id in access.secretary_block_ids
            since = moved_in.get(channel.block_id)
        elif channel.kind == "secretaries":
            works_here = works_here or "secretary" in access.roles
        else:
            works_here = works_here or bool(access.roles & set(_STAFF))
        if works_here or since is not None:
            moderator = access.is_office or (
                channel.block_id is not None and channel.block_id in access.secretary_block_ids
            )
            seats.append(Seat(channel, moderator, None if works_here else since))
    return seats


async def find_seat(db: AsyncSession, access: Access, channel_id: UUID) -> Seat:
    for seat in await my_seats(db, access):
        if seat.channel.id == channel_id:
            return seat
    raise NotFound("channel_not_found", "Group not found")


def require_moderator(seat: Seat) -> None:
    if not seat.is_moderator:
        raise Forbidden("not_allowed", "Only the office can do this")


async def find_message(
    db: AsyncSession, access: Access, message_id: UUID, *, lock: bool = False
) -> tuple[Seat, ChatMessage]:
    query = select(ChatMessage).where(
        ChatMessage.id == message_id, ChatMessage.society_id == access.society.id
    )
    message = await db.scalar(query.with_for_update() if lock else query)
    if message is not None:
        for seat in await my_seats(db, access):
            if seat.channel.id == message.channel_id and (
                seat.since is None or message.created_at >= seat.since
            ):
                return seat, message
    raise NotFound("message_not_found", "Message not found")


async def member_user_ids(db: AsyncSession, channel: ChatChannel) -> set[UUID]:
    """Everyone in the group with an account, for pushes. Must agree with ``my_seats``."""
    staff = select(Membership.user_id).where(
        Membership.society_id == channel.society_id, Membership.status == "active"
    )
    office = Membership.role.in_(_OFFICE)
    residents = None
    if channel.kind == "society":
        residents = select(Occupancy.user_id)
    elif channel.kind == "block":
        staff = staff.where(office | (Membership.block_id == channel.block_id))
        residents = select(Occupancy.user_id).join(Flat, Flat.id == Occupancy.flat_id)
        residents = residents.where(Flat.block_id == channel.block_id)
    elif channel.kind == "secretaries":
        staff = staff.where(office | (Membership.role == "secretary"))
    else:
        staff = staff.where(Membership.role.in_(_STAFF))
    found = set(await db.scalars(staff))
    if residents is not None:
        found |= set(
            await db.scalars(
                residents.where(
                    Occupancy.society_id == channel.society_id, Occupancy.status == "active"
                )
            )
        )
    return {user_id for user_id in found if user_id is not None}
