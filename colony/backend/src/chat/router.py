from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from src.chat import service, views
from src.chat.schemas import (
    BlockedUser,
    BlockIn,
    ChannelOut,
    ChannelPatch,
    MessageIn,
    MessageOut,
    MessagePage,
    MuteIn,
    ReadIn,
    ReportIn,
    ReportOut,
    RequestLinkIn,
    ResolveIn,
    SilenceIn,
)
from src.identity.dependencies import CurrentUser, get_current_user
from src.properties.access import Access, get_access
from src.shared.database import get_db_session

router = APIRouter(prefix="/api", tags=["chat"])
S = "/societies/{society_id}/chat"
C = S + "/channels/{channel_id}"
M = S + "/messages/{message_id}"


@router.get(S + "/channels", response_model=list[ChannelOut])
async def list_channels(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[ChannelOut]:
    """My groups. They follow from my flats and roles; nobody is added by hand."""
    return await views.list_channels(db, access)


@router.patch(C, status_code=204)
async def change_channel(
    channel_id: UUID,
    body: ChannelPatch,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.change_channel(db, access, channel_id, body)


@router.get(C + "/messages", response_model=MessagePage)
async def list_messages(
    channel_id: UUID,
    before: int | None = Query(default=None, ge=1),
    limit: int = Query(default=50, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> MessagePage:
    """The newest page, or the one above ``before``. Only since I moved in."""
    return await views.list_messages(db, access, channel_id, before=before, limit=limit)


@router.post(C + "/messages", response_model=MessageOut, status_code=201)
async def post_message(
    channel_id: UUID,
    body: MessageIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> MessageOut:
    return await service.post(db, access, channel_id, body)


@router.post(C + "/read", status_code=204)
async def mark_channel_read(
    channel_id: UUID,
    body: ReadIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.mark_read(db, access, channel_id, body.seq)


@router.put(C + "/mute", status_code=204)
async def mute_channel(
    channel_id: UUID,
    body: MuteIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.set_muted(db, access, channel_id, body.is_muted)


@router.put(C + "/members/{user_id}/silence", status_code=204)
async def silence_member(
    channel_id: UUID,
    user_id: UUID,
    body: SilenceIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """They can still read, but not post."""
    await service.silence(db, access, channel_id, user_id, body.hours)


@router.post(M + "/remove", status_code=204)
async def remove_message(
    message_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.remove(db, access, message_id)


@router.post(M + "/report", status_code=204)
async def report_message(
    message_id: UUID,
    body: ReportIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.report(db, access, message_id, body.reason)


@router.post(M + "/request", status_code=204)
async def link_message_to_request(
    message_id: UUID,
    body: RequestLinkIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """After making a request from a message, so the group sees its number."""
    await service.link_request(db, access, message_id, body.request_id)


@router.get(S + "/reports", response_model=list[ReportOut])
async def list_chat_reports(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[ReportOut]:
    return await views.list_reports(db, access)


@router.post(S + "/reports/{message_id}/resolve", status_code=204)
async def resolve_chat_report(
    message_id: UUID,
    body: ResolveIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.resolve(db, access, message_id, body.resolution)


@router.post(S + "/blocked-users", status_code=204)
async def block_user(
    body: BlockIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """I stop seeing this person's chat messages. They are not told."""
    await service.block_user(db, access, body.user_id)


@router.get("/me/blocked-users", response_model=list[BlockedUser])
async def list_blocked_users(
    current: CurrentUser = Depends(get_current_user), db: AsyncSession = Depends(get_db_session)
) -> list[BlockedUser]:
    return await service.list_blocked(db, current.id)


@router.delete("/me/blocked-users/{user_id}", status_code=204)
async def unblock_user(
    user_id: UUID,
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.unblock_user(db, current.id, user_id)
