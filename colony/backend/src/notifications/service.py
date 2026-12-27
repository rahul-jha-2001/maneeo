from collections.abc import Iterable
from dataclasses import dataclass
from typing import Any
from uuid import UUID, uuid4

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.notifications.models import Notification
from src.shared.jobs import enqueue

PUSH_JOB = "push"


@dataclass(frozen=True)
class Text:
    title: str
    body: str


@dataclass(frozen=True)
class Message:
    en: Text
    hi: Text


async def notify(
    db: AsyncSession,
    *,
    society_id: UUID,
    user_ids: Iterable[UUID],
    kind: str,
    message: Message,
    link: dict[str, Any],
    urgent: bool = False,
) -> None:
    """Save an inbox entry and a push job per user, in the current transaction.

    ``link`` tells the app which screen to open, e.g. {"screen": "visit", "id": "..."}.
    ``urgent`` pushes use the loudest channel; keep it for visitors.
    """
    wanted = set(user_ids)
    if not wanted:
        return
    users = (
        await db.scalars(select(User).where(User.id.in_(wanted), User.is_active.is_(True)))
    ).all()
    for user in users:
        text = message.hi if user.language == "hi" else message.en
        notification = Notification(
            id=uuid4(),
            user_id=user.id,
            society_id=society_id,
            kind=kind,
            title=text.title,
            body=text.body,
            link=link,
        )
        db.add(notification)
        enqueue(db, PUSH_JOB, {"notification_id": str(notification.id), "urgent": urgent})
