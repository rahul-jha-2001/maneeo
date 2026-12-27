import asyncio
from datetime import timedelta
from typing import Any
from uuid import UUID

from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import PushDevice
from src.notifications.models import Notification
from src.notifications.push import PushFailed, PushMessage, get_push_sender
from src.notifications.service import PUSH_JOB
from src.shared.jobs import job_handler
from src.shared.models import utc_now

# A visitor alert that arrives later than this only confuses.
_URGENT_STALE = timedelta(minutes=2)


@job_handler(PUSH_JOB)
async def send_push(db: AsyncSession, payload: dict[str, Any]) -> None:
    notification = await db.get(Notification, UUID(payload["notification_id"]))
    if notification is None:
        return
    urgent, loud = bool(payload["urgent"]), bool(payload.get("loud"))
    if urgent and utc_now() - notification.created_at > _URGENT_STALE:
        return
    mine = PushDevice.user_id == notification.user_id
    tokens = set(await db.scalars(select(PushDevice.fcm_token).where(mine)))
    if not tokens:
        return
    data = {key: str(value) for key, value in notification.link.items() if value is not None}
    data |= {"notification_id": str(notification.id), "kind": notification.kind}
    messages = [
        PushMessage(token, notification.title, notification.body, data, urgent, loud)
        for token in sorted(tokens)
    ]
    result = await asyncio.to_thread(get_push_sender().send, messages)
    if result.rejected:
        await db.execute(delete(PushDevice).where(mine, PushDevice.fcm_token.in_(result.rejected)))
    # Retry only when nobody was reached, so no phone gets the same alert twice.
    if result.failed and not result.sent:
        await db.commit()
        raise PushFailed
