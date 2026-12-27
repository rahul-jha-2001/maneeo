from collections.abc import Sequence
from typing import Any
from uuid import UUID, uuid4

from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.requests.models import ServiceRequest, ServiceRequestEvent, ServiceRequestFile


async def check_photos(
    db: AsyncSession, society_id: UUID, user_id: UUID, photo_ids: Sequence[UUID]
) -> list[UUID]:
    wanted = list(dict.fromkeys(photo_ids))
    if wanted:
        await files.require_files(
            db, society_id=society_id, file_ids=wanted, purpose="request", user_id=user_id
        )
    return wanted


async def add_event(
    db: AsyncSession,
    request: ServiceRequest,
    kind: str,
    actor_user_id: UUID | None,
    *,
    photo_ids: Sequence[UUID] = (),
    **values: Any,
) -> None:
    event = ServiceRequestEvent(
        id=uuid4(),
        society_id=request.society_id,
        request_id=request.id,
        kind=kind,
        actor_user_id=actor_user_id,
        **values,
    )
    db.add(event)
    await db.flush()
    db.add_all(
        ServiceRequestFile(society_id=request.society_id, event_id=event.id, file_id=file_id)
        for file_id in photo_ids
    )
