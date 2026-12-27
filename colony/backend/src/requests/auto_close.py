from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Society
from src.requests.events import add_event
from src.requests.models import ServiceRequest
from src.requests.notices import current_raiser, tell
from src.shared.jobs import periodic
from src.shared.models import utc_now

BATCH = 500


@periodic("close_done_requests", every_seconds=900)
async def close_done_requests(db: AsyncSession) -> None:
    wait = func.make_interval(0, 0, 0, Society.request_auto_close_days)
    due = await db.scalars(
        select(ServiceRequest)
        .join(Society, Society.id == ServiceRequest.society_id)
        .where(ServiceRequest.status == "done", ServiceRequest.done_at < func.now() - wait)
        .order_by(ServiceRequest.done_at)
        .limit(BATCH)
        .with_for_update(of=ServiceRequest, skip_locked=True)
    )
    for request in due:
        request.status = "closed"
        request.closed_at = utc_now()
        request.version += 1
        await add_event(db, request, "status", None, from_status="done", to_status="closed")
        raiser = await current_raiser(db, request)
        await tell(db, request, "closed", raiser, actor_user_id=None)
