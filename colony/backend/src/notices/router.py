from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from src.notices import service
from src.notices.schemas import NoticeIn, NoticeOut, NoticeReaders
from src.properties.access import Access, get_access
from src.shared.database import get_db_session
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page

router = APIRouter(prefix="/api/societies/{society_id}/notices", tags=["notices"])


@router.get("", response_model=Page[NoticeOut])
async def list_notices(
    unread: bool = False,
    before: Cursor | None = PageStart,
    limit: int = Query(default=30, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> Page[NoticeOut]:
    """Notices for me. Withdrawn and expired ones only for those who can manage them."""
    return await service.list_page(db, access, unread=unread, before=before, limit=limit)


@router.post("", response_model=NoticeOut, status_code=201)
async def post_notice(
    body: NoticeIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> NoticeOut:
    """The office posts to anyone; a secretary only to their own blocks."""
    return await service.create(db, access, body)


@router.get("/{notice_id}", response_model=NoticeOut)
async def get_notice(
    notice_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> NoticeOut:
    return await service.get_one(db, access, notice_id)


@router.post("/{notice_id}/read", status_code=204)
async def mark_notice_read(
    notice_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await service.mark_read(db, access, notice_id)


@router.get("/{notice_id}/readers", response_model=NoticeReaders)
async def notice_readers(
    notice_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> NoticeReaders:
    """How many residents have read it, and who has not."""
    return await service.readers(db, access, notice_id)


@router.post("/{notice_id}/withdraw", response_model=NoticeOut)
async def withdraw_notice(
    notice_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> NoticeOut:
    return await service.withdraw(db, access, notice_id)
