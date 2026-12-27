"""The builder gives a property to its residents. It cannot be undone from the app."""

from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.phone import normalize_in_phone
from src.properties.access import Access
from src.properties.common import account_ids
from src.properties.models import Membership, Society
from src.properties.schemas import HandoverIn
from src.shared.audit import record_audit
from src.shared.errors import Conflict, Forbidden, Unprocessable
from src.shared.models import utc_now

# People who ran the office for the builder. Guards, workers and block secretaries stay.
OFFICE_ROLES = ("admin", "manager", "treasurer")


async def hand_over(db: AsyncSession, access: Access, body: HandoverIn) -> None:
    if access.org_role != "owner":
        raise Forbidden("owner_only", "Only the builder's owner can do this")
    society = await db.scalar(
        select(Society)
        .where(Society.id == access.society.id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    if society is None or society.organization_id is None:
        raise Conflict("already_handed_over", "This property is already handed over")
    if body.confirm_name.strip().casefold() != society.name.strip().casefold():
        raise Unprocessable("name_does_not_match", "Type the property's name exactly")
    phone = normalize_in_phone(body.admin_phone)
    user_id = (await account_ids(db, [phone])).get(phone)
    if user_id is None:
        # Otherwise one mistyped number would leave the property with nobody in charge.
        raise Conflict("admin_not_joined", "The new admin must log in to the app once first")
    mine = Membership.society_id == society.id
    keep = await db.scalar(
        select(Membership).where(
            mine,
            Membership.role == "admin",
            Membership.phone == phone,
            Membership.status != "removed",
        )
    )
    if keep is None:
        keep = Membership(
            society_id=society.id,
            role="admin",
            phone=phone,
            name=body.admin_name,
            user_id=user_id,
            status="active",
        )
        db.add(keep)
    keep.status, keep.user_id = "active", user_id
    await db.flush()
    await db.execute(
        update(Membership)
        .where(
            mine,
            Membership.role.in_(OFFICE_ROLES),
            Membership.status != "removed",
            Membership.id != keep.id,
        )
        .values(status="removed")
    )
    organization_id = society.organization_id
    society.organization_id, society.handed_over_at = None, utc_now()
    record_audit(
        db,
        action="society.handed_over",
        entity_type="society",
        entity_id=society.id,
        actor_user_id=access.user.id,
        society_id=society.id,
        organization_id=organization_id,
        details={"new_admin_membership_id": str(keep.id)},
    )
    await db.commit()
