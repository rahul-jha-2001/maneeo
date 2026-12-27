"""Who owns or lives in a flat: adding, changing and ending a stay."""

from datetime import date
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.access import Access, not_allowed
from src.properties.common import audit, flush_unique, society_today
from src.properties.flats import find_flat
from src.properties.households import close_household, head_of_household
from src.properties.models import HOME, FlatUser
from src.properties.people import find_or_add
from src.properties.schemas import FlatUserIn, FlatUserOut, FlatUserPatch
from src.shared.errors import Conflict, Forbidden, NotFound, Unprocessable


def _may_manage_family(access: Access, flat_id: UUID) -> bool:
    own = access.home_in(flat_id)
    return own is not None and own.lives_here and own.relation in ("owner", "tenant")


async def add_flat_user(db: AsyncSession, access: Access, body: FlatUserIn) -> FlatUserOut:
    today = society_today(access.society)
    starts_on = body.starts_on or today
    sees_bills, pays_bills = body.sees_bills, body.pays_bills
    head_id = None
    if not access.can("people"):
        if body.relation != "family" or not _may_manage_family(access, body.flat_id):
            raise Forbidden("family_only", "You can only add family to your own home")
        # A resident cannot backdate someone into an earlier household's records.
        starts_on, sees_bills, pays_bills = today, False, False
        own = access.home_in(body.flat_id)
        head_id = own.id if own else None
    if starts_on > today:
        raise Unprocessable("starts_in_future", "The start date cannot be in the future")
    await find_flat(db, access.society.id, body.flat_id)
    if body.relation == "family" and head_id is None:
        head_id = await head_of_household(db, access.society.id, body.flat_id)
    person = await find_or_add(db, body.name, body.phone)
    if pays_bills is None:
        pays_bills = body.relation != "family"
    flat_user = FlatUser(
        society_id=access.society.id,
        flat_id=body.flat_id,
        user_id=person.id,
        relation=body.relation,
        household_of_id=head_id,
        lives_here=body.lives_here,
        approves_visitors=body.lives_here and body.approves_visitors,
        sees_bills=sees_bills,
        pays_bills=sees_bills and pays_bills,
        added_by_user_id=access.user.id,
        starts_on=starts_on,
    )
    db.add(flat_user)
    await flush_unique(db, "already_added", "This person is already on this flat")
    fields = sorted(body.model_dump(exclude={"flat_id"}))
    audit(db, access, "flat_user.added", "flat_user", flat_user.id, fields=fields)
    return FlatUserOut.of(flat_user, person)


async def _find(db: AsyncSession, access: Access, flat_user_id: UUID) -> tuple[FlatUser, User]:
    row = (
        await db.execute(
            select(FlatUser, User)
            .join(User, User.id == FlatUser.user_id)
            .where(FlatUser.society_id == access.society.id, FlatUser.id == flat_user_id)
            .with_for_update(of=FlatUser)
        )
    ).one_or_none()
    if row is None or not (access.can("people") or row.FlatUser.flat_id in access.flat_ids):
        raise NotFound("flat_user_not_found", "Person not found")
    if row.FlatUser.relation not in HOME:
        raise Conflict("household_help", "Change household help on their own page")
    if row.FlatUser.status == "ended":
        raise Conflict("already_ended", "This stay has ended")
    return row.FlatUser, row.User


async def update_flat_user(
    db: AsyncSession, access: Access, flat_user_id: UUID, body: FlatUserPatch
) -> FlatUserOut:
    if not access.can("people"):
        raise not_allowed()
    flat_user, person = await _find(db, access, flat_user_id)
    changes = body.model_dump(exclude_unset=True, exclude_none=True)
    for key, value in changes.items():
        setattr(flat_user, key, value)
    flat_user.pays_bills = flat_user.pays_bills and flat_user.sees_bills
    if not flat_user.lives_here:
        flat_user.approves_visitors = False
        if "lives_here" in changes:
            await close_household(db, flat_user, society_today(access.society))
    if changes:
        audit(db, access, "flat_user.updated", "flat_user", flat_user.id, fields=sorted(changes))
    return FlatUserOut.of(flat_user, person)


async def end_flat_user(
    db: AsyncSession, access: Access, flat_user_id: UUID, ends_on: date | None
) -> FlatUserOut:
    flat_user, person = await _find(db, access, flat_user_id)
    if not access.can("people") and not (
        flat_user.relation == "family" and _may_manage_family(access, flat_user.flat_id)
    ):
        raise Forbidden("family_only", "You can only remove family from your own home")
    today = society_today(access.society)
    ends_on = ends_on or today
    if not flat_user.starts_on <= ends_on <= today:
        raise Unprocessable("invalid_end_date", "Choose a date between the start date and today")
    flat_user.status = "ended"
    flat_user.ends_on = ends_on
    await close_household(db, flat_user, ends_on)
    audit(db, access, "flat_user.ended", "flat_user", flat_user.id, fields=["ends_on", "status"])
    return FlatUserOut.of(flat_user, person)
