from datetime import datetime, time
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access
from src.properties.models import Flat
from src.requests.models import ServiceRequest
from src.requests.rules import Actor
from src.shared.errors import NotFound


def flat_history_start(access: Access) -> dict[UUID, datetime]:
    """Per flat, the earliest moment whose requests this resident may see."""
    zone = ZoneInfo(access.society.timezone)
    starts: dict[UUID, datetime] = {}
    for occupancy in access.occupancies:
        start = datetime.combine(occupancy.starts_on, time.min, zone)
        starts[occupancy.flat_id] = min(start, starts.get(occupancy.flat_id, start))
    return starts


async def actor_for(db: AsyncSession, access: Access, request: ServiceRequest) -> Actor:
    flat_id = request.flat_id
    in_flat = flat_id in access.flat_ids
    block_id = None
    if flat_id is not None and access.secretary_block_ids:
        block_id = await db.scalar(select(Flat.block_id).where(Flat.id == flat_id))
    start = flat_history_start(access).get(flat_id) if flat_id else None
    return Actor(
        office=access.is_office,
        assigned_worker=request.assigned_to_membership_id in access.worker_membership_ids,
        # Moving out of the flat ends what raising the request allowed.
        raiser=request.raised_by_user_id == access.user.id
        and (flat_id is None or in_flat or access.is_office),
        flat_member=start is not None and request.created_at >= start,
        secretary=block_id in access.secretary_block_ids,
    )


async def find_request(
    db: AsyncSession, access: Access, request_id: UUID, *, lock: bool = False
) -> tuple[ServiceRequest, Actor]:
    query = select(ServiceRequest).where(
        ServiceRequest.society_id == access.society.id, ServiceRequest.id == request_id
    )
    if lock:
        query = query.with_for_update()
    request = await db.scalar(query)
    if request is not None:
        actor = await actor_for(db, access, request)
        if actor.can_see:
            return request, actor
    raise NotFound("request_not_found", "Request not found")
