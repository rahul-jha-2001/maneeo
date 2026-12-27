"""Who owns or lives in a flat: adding, changing and ending a stay."""

from datetime import date
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.phone import normalize_in_phone
from src.properties.access import Access
from src.properties.common import account_ids, audit, flush_unique, society_today
from src.properties.flats import find_flat
from src.properties.households import close_household, head_of_household
from src.properties.models import Occupancy
from src.properties.schemas import OccupancyIn, OccupancyPatch
from src.shared.errors import Conflict, Forbidden, NotFound, Unprocessable


def _may_manage_family(access: Access, flat_id: UUID) -> bool:
    own = access.occupancy_for(flat_id)
    return own is not None and own.lives_here and own.relation in ("owner", "tenant")


async def add_occupancy(db: AsyncSession, access: Access, body: OccupancyIn) -> Occupancy:
    today = society_today(access.society)
    starts_on = body.starts_on or today
    sees_bills = body.sees_bills
    head_id = None
    if not access.is_office:
        if body.relation != "family" or not _may_manage_family(access, body.flat_id):
            raise Forbidden("family_only", "You can only add family to your own home")
        # A resident cannot backdate someone into an earlier household's records.
        starts_on, sees_bills = today, False
        own = access.occupancy_for(body.flat_id)
        head_id = own.id if own else None
    if starts_on > today:
        raise Unprocessable("starts_in_future", "The start date cannot be in the future")
    await find_flat(db, access.society.id, body.flat_id)
    if body.relation == "family" and head_id is None:
        head_id = await head_of_household(db, access.society.id, body.flat_id)
    phone = normalize_in_phone(body.phone)
    user_id = (await account_ids(db, [phone])).get(phone)
    occupancy = Occupancy(
        society_id=access.society.id,
        flat_id=body.flat_id,
        user_id=user_id,
        name=body.name,
        phone=phone,
        relation=body.relation,
        household_of_id=head_id,
        lives_here=body.lives_here,
        approves_visitors=body.lives_here and body.approves_visitors,
        sees_bills=sees_bills,
        status="active" if user_id else "invited",
        starts_on=starts_on,
    )
    db.add(occupancy)
    await flush_unique(db, "already_added", "This person is already on this flat")
    fields = sorted(body.model_dump(exclude={"flat_id"}))
    audit(db, access, "occupancy.added", "occupancy", occupancy.id, fields=fields)
    return occupancy


async def _find(db: AsyncSession, access: Access, occupancy_id: UUID) -> Occupancy:
    occupancy = await db.scalar(
        select(Occupancy)
        .where(Occupancy.society_id == access.society.id, Occupancy.id == occupancy_id)
        .with_for_update()
    )
    if occupancy is None or not (access.is_office or occupancy.flat_id in access.flat_ids):
        raise NotFound("occupancy_not_found", "Person not found")
    return occupancy


async def update_occupancy(
    db: AsyncSession, access: Access, occupancy_id: UUID, body: OccupancyPatch
) -> Occupancy:
    occupancy = await _find(db, access, occupancy_id)
    if occupancy.status == "ended":
        raise Conflict("already_ended", "This stay has ended")
    changes = body.model_dump(exclude_unset=True, exclude_none=True)
    for key, value in changes.items():
        setattr(occupancy, key, value)
    if not occupancy.lives_here:
        occupancy.approves_visitors = False
        if "lives_here" in changes:
            await close_household(db, occupancy, society_today(access.society))
    if changes:
        audit(db, access, "occupancy.updated", "occupancy", occupancy.id, fields=sorted(changes))
    return occupancy


async def end_occupancy(
    db: AsyncSession, access: Access, occupancy_id: UUID, ends_on: date | None
) -> Occupancy:
    occupancy = await _find(db, access, occupancy_id)
    if not access.is_office and not (
        occupancy.relation == "family" and _may_manage_family(access, occupancy.flat_id)
    ):
        raise Forbidden("family_only", "You can only remove family from your own home")
    if occupancy.status == "ended":
        raise Conflict("already_ended", "This stay has ended")
    today = society_today(access.society)
    ends_on = ends_on or today
    if not occupancy.starts_on <= ends_on <= today:
        raise Unprocessable("invalid_end_date", "Choose a date between the start date and today")
    occupancy.status = "ended"
    occupancy.ends_on = ends_on
    await close_household(db, occupancy, ends_on)
    audit(db, access, "occupancy.ended", "occupancy", occupancy.id, fields=["ends_on", "status"])
    return occupancy
