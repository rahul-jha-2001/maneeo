from datetime import date
from uuid import UUID

from sqlalchemy import delete, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import PushDevice, User
from src.identity.schemas import Me, MeFlat, MeOrganization, MeRole, MeSociety, MeUser
from src.notifications.models import Notification
from src.properties.households import close_household
from src.properties.models import (
    Block,
    Flat,
    Membership,
    Occupancy,
    Organization,
    OrganizationMember,
    Society,
)
from src.shared.audit import record_audit
from src.shared.models import utc_now


async def accept_invites(db: AsyncSession, user: User) -> None:
    """Link everything the office prepared for this verified phone number."""
    for organization_member in await db.scalars(
        select(OrganizationMember).where(
            OrganizationMember.phone == user.phone, OrganizationMember.status == "invited"
        )
    ):
        organization_member.user_id = user.id
        organization_member.status = "active"
        record_audit(
            db,
            action="organization_member.accepted",
            entity_type="organization_member",
            entity_id=organization_member.id,
            actor_user_id=user.id,
            organization_id=organization_member.organization_id,
        )
    memberships = await db.scalars(
        select(Membership).where(Membership.phone == user.phone, Membership.status == "invited")
    )
    occupancies = await db.scalars(
        select(Occupancy).where(Occupancy.phone == user.phone, Occupancy.status == "invited")
    )
    rows: list[Membership | Occupancy] = [*memberships, *occupancies]
    for row in rows:
        row.user_id = user.id
        row.status = "active"
        if not user.display_name:
            user.display_name = row.name
        kind = "membership" if isinstance(row, Membership) else "occupancy"
        record_audit(
            db,
            action=f"{kind}.accepted",
            entity_type=kind,
            entity_id=row.id,
            actor_user_id=user.id,
            society_id=row.society_id,
        )


async def build_me(db: AsyncSession, user: User) -> Me:
    organizations = (
        await db.execute(
            select(Organization.id, Organization.name, OrganizationMember.role)
            .join(OrganizationMember, OrganizationMember.organization_id == Organization.id)
            .where(OrganizationMember.user_id == user.id, OrganizationMember.status == "active")
            .order_by(Organization.name)
        )
    ).all()
    memberships = (
        await db.scalars(
            select(Membership).where(Membership.user_id == user.id, Membership.status == "active")
        )
    ).all()
    flats = (
        await db.execute(
            select(Occupancy, Block.name, Flat.number)
            .join(Flat, Flat.id == Occupancy.flat_id)
            .join(Block, Block.id == Flat.block_id)
            .where(Occupancy.user_id == user.id, Occupancy.status == "active")
            .order_by(Block.sort_order, Block.name, Flat.number)
        )
    ).all()
    society_ids = {m.society_id for m in memberships} | {o.society_id for o, _, _ in flats}
    societies = await db.scalars(
        select(Society)
        .where(
            or_(
                Society.id.in_(society_ids),
                Society.organization_id.in_([row.id for row in organizations]),
            )
        )
        .order_by(Society.name)
    )
    return Me(
        user=MeUser.model_validate(
            {
                "id": user.id,
                "name": user.display_name,
                "phone": user.phone,
                "language": user.language,
            }
        ),
        organizations=[MeOrganization.model_validate(row) for row in organizations],
        societies=[
            MeSociety(
                id=society.id,
                name=society.name,
                roles=[
                    MeRole.model_validate(
                        {"membership_id": m.id, "role": m.role, "block_id": m.block_id}
                    )
                    for m in memberships
                    if m.society_id == society.id
                ],
                flats=[
                    MeFlat.model_validate(
                        {
                            "id": o.flat_id,
                            "occupancy_id": o.id,
                            "label": f"{block}-{number}",
                            "relation": o.relation,
                            "lives_here": o.lives_here,
                            "approves_visitors": o.approves_visitors,
                            "sees_bills": o.sees_bills,
                        }
                    )
                    for o, block, number in flats
                    if o.society_id == society.id
                ],
            )
            for society in societies
        ],
    )


async def is_last_admin(db: AsyncSession, user_id: UUID) -> bool:
    """True if a property with no builder would be left without an admin."""
    societies = (
        await db.scalars(
            select(Society.id)
            .join(Membership, Membership.society_id == Society.id)
            .where(
                Society.organization_id.is_(None),
                Membership.user_id == user_id,
                Membership.role == "admin",
                Membership.status == "active",
            )
            .order_by(Society.id)
            .with_for_update(of=Society)
        )
    ).all()
    others = await db.scalars(
        select(Membership.society_id).where(
            Membership.society_id.in_(societies),
            Membership.role == "admin",
            Membership.status == "active",
            Membership.user_id != user_id,
        )
    )
    return bool(set(societies) - set(others))


async def delete_account(db: AsyncSession, user_id: UUID, today: date) -> None:
    """Remove the person's details and access. Register and request history stay, nameless."""
    user = await db.get_one(User, user_id, with_for_update=True)
    user.firebase_uid = None
    user.phone = None
    user.display_name = "Deleted user"
    user.is_active = False
    user.deleted_at = utc_now()
    await db.execute(
        update(Membership)
        .where(Membership.user_id == user_id)
        .values(status="removed", phone=None, name="Deleted user", pin_hash=None)
    )
    stays = await db.scalars(
        select(Occupancy).where(Occupancy.user_id == user_id, Occupancy.status != "ended")
    )
    for stay in stays.all():
        stay.status = "ended"
        stay.ends_on = max(stay.starts_on, today)
        await close_household(db, stay, today)
    await db.execute(
        update(Occupancy)
        .where(Occupancy.user_id == user_id)
        .values(phone=None, name="Deleted user")
    )
    await db.execute(
        update(OrganizationMember)
        .where(OrganizationMember.user_id == user_id)
        .values(status="removed", phone="")
    )
    await db.execute(delete(PushDevice).where(PushDevice.user_id == user_id))
    await db.execute(delete(Notification).where(Notification.user_id == user_id))
