"""One row of numbers per property, for the builder. Totals only: no resident is named, so a
viewer may see them too."""

from uuid import UUID

from fastapi import APIRouter, Depends
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.books import standings
from src.billing.models import Payment
from src.gate.register import today_numbers
from src.identity.dependencies import CurrentUser, get_current_user
from src.properties.common import society_today
from src.properties.models import Flat, Occupancy, Society
from src.properties.organizations import list_societies, require_organization
from src.requests.views import counts as request_counts
from src.shared.database import get_db_session
from src.shared.schemas import ApiOut

router = APIRouter(prefix="/api", tags=["dashboard"])


class PropertyNumbers(ApiOut):
    society_id: UUID
    name: str
    city: str | None
    flats: int
    flats_on_app: int  # someone in the flat has joined
    entries_today: int
    flagged_today: int
    open_requests: int
    overdue_requests: int
    due_paise: int
    overdue_flats: int
    collected_this_month_paise: int


async def _numbers(db: AsyncSession, society: Society) -> PropertyNumbers:
    today = society_today(society)
    in_use = (Flat.society_id == society.id, Flat.is_active.is_(True))
    joined = (
        select(Occupancy.id)
        .where(
            Occupancy.flat_id == Flat.id,
            Occupancy.status == "active",
            Occupancy.user_id.is_not(None),
        )
        .exists()
    )
    flats, on_app = (
        await db.execute(
            select(func.count(), func.count().filter(joined)).select_from(Flat).where(*in_use)
        )
    ).one()
    gate = await today_numbers(db, society)
    requests = await request_counts(db, society.id)
    owed = (await standings(db, society.id)).values()
    collected = await db.scalar(
        select(func.sum(Payment.amount_paise)).where(
            Payment.society_id == society.id,
            Payment.reversed_at.is_(None),
            Payment.received_on >= today.replace(day=1),
        )
    )
    return PropertyNumbers(
        society_id=society.id,
        name=society.name,
        city=society.city,
        flats=flats,
        flats_on_app=on_app,
        entries_today=gate.entries_today,
        flagged_today=gate.flagged_today,
        open_requests=requests.queued + requests.in_progress,
        overdue_requests=requests.overdue,
        due_paise=sum(s.due_paise for s in owed),
        overdue_flats=sum(s.oldest_unpaid is not None and s.oldest_unpaid < today for s in owed),
        collected_this_month_paise=int(collected or 0),
    )


@router.get("/organizations/{organization_id}/dashboard", response_model=list[PropertyNumbers])
async def get_dashboard(
    organization_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> list[PropertyNumbers]:
    """Builder owner or viewer."""
    await require_organization(db, organization_id, user.id, owner=False)
    return [await _numbers(db, s) for s in await list_societies(db, organization_id)]
