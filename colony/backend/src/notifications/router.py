from datetime import datetime

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, get_current_user
from src.notifications.schemas import NotificationOut, UnreadCount
from src.shared.database import get_db_session
from src.shared.schemas import Page

router = APIRouter(prefix="/api/me/notifications", tags=["notifications"])


@router.get("", response_model=Page[NotificationOut])
async def list_notifications(
    before: datetime | None = None,
    limit: int = Query(default=30, ge=1, le=100),
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> Page[NotificationOut]:
    raise NotImplementedError


@router.get("/unread", response_model=UnreadCount)
async def unread_count(
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> UnreadCount:
    raise NotImplementedError


@router.post("/read-all", status_code=status.HTTP_204_NO_CONTENT)
async def mark_all_read(
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    raise NotImplementedError
