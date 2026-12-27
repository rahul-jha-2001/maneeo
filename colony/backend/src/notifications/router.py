from uuid import UUID

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, get_current_user
from src.notifications.models import Notification
from src.notifications.schemas import NotificationOut, UnreadCount
from src.shared.database import get_db_session
from src.shared.models import utc_now
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page

router = APIRouter(prefix="/api/me/notifications", tags=["notifications"])


@router.get("", response_model=Page[NotificationOut])
async def list_notifications(
    before: Cursor | None = PageStart,
    limit: int = Query(default=30, ge=1, le=100),
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> Page[NotificationOut]:
    query = select(Notification).where(Notification.user_id == current.id)
    if before is not None:
        query = query.where(before.older(Notification.created_at, Notification.id))
    query = query.order_by(Notification.created_at.desc(), Notification.id.desc())
    rows = (await db.scalars(query.limit(limit + 1))).all()
    items = [NotificationOut.model_validate(row) for row in rows[:limit]]
    more = len(rows) > limit
    return Page[NotificationOut](
        items=items,
        next_before=str(Cursor(items[-1].created_at, items[-1].id)) if more else None,
    )


@router.get("/unread", response_model=UnreadCount)
async def unread_count(
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> UnreadCount:
    unread = await db.scalar(
        select(func.count())
        .select_from(Notification)
        .where(Notification.user_id == current.id, Notification.read_at.is_(None))
    )
    return UnreadCount(unread=unread or 0)


@router.post("/read-all", status_code=status.HTTP_204_NO_CONTENT)
async def mark_all_read(
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await db.execute(
        update(Notification)
        .where(Notification.user_id == current.id, Notification.read_at.is_(None))
        .values(read_at=utc_now())
    )
    await db.commit()


@router.post("/{notification_id}/read", status_code=status.HTTP_204_NO_CONTENT)
async def mark_read(
    notification_id: UUID,
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """Changes nothing when it is already read or is not yours."""
    await db.execute(
        update(Notification)
        .where(
            Notification.id == notification_id,
            Notification.user_id == current.id,
            Notification.read_at.is_(None),
        )
        .values(read_at=utc_now())
    )
    await db.commit()
