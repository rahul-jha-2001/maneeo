from datetime import date
from uuid import UUID

from sqlalchemy import delete, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateCode
from src.gate.shifts import end_for_user
from src.identity.models import PushDevice, User
from src.identity.schemas import Me, MeFlat, MeRole, MeSociety, MeUser
from src.notifications.models import Notification
from src.properties.access import ROLE_PERMISSIONS
from src.properties.common import flat_label
from src.properties.households import close_household
from src.properties.models import HOME, Block, Flat, FlatUser, Society, SocietyRole
from src.properties.staff import societies_without
from src.shared.models import utc_now


async def build_me(db: AsyncSession, user: User) -> Me:
    society_roles = (
        await db.scalars(
            select(SocietyRole).where(
                SocietyRole.user_id == user.id, SocietyRole.status == "active"
            )
        )
    ).all()
    homes = (
        await db.execute(
            select(FlatUser, Block.name, Flat.number)
            .join(Flat, Flat.id == FlatUser.flat_id)
            .outerjoin(Block, Block.id == Flat.block_id)
            .where(
                FlatUser.user_id == user.id,
                FlatUser.status == "active",
                FlatUser.relation.in_(HOME),
            )
            .order_by(Block.sort_order, Block.name, Flat.number)
        )
    ).all()
    society_ids = {r.society_id for r in society_roles} | {o.society_id for o, _, _ in homes}
    societies = await db.scalars(
        select(Society).where(Society.id.in_(society_ids)).order_by(Society.name)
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
        societies=[
            MeSociety(
                id=society.id,
                name=society.name,
                roles=[
                    MeRole.model_validate(
                        {
                            "role_id": r.id,
                            "role": r.role,
                            "block_id": r.block_id,
                            "permissions": sorted(ROLE_PERMISSIONS[r.role]),
                        }
                    )
                    for r in society_roles
                    if r.society_id == society.id
                ],
                flats=[
                    MeFlat.model_validate(
                        {
                            "id": o.flat_id,
                            "flat_user_id": o.id,
                            "label": flat_label(block, number),
                            "relation": o.relation,
                            "lives_here": o.lives_here,
                            "approves_visitors": o.approves_visitors,
                            "sees_bills": o.sees_bills,
                        }
                    )
                    for o, block, number in homes
                    if o.society_id == society.id
                ],
            )
            for society in societies
        ],
    )


async def is_last_admin(db: AsyncSession, user_id: UUID) -> bool:
    """True if a society would be left with no admin who can log in."""
    societies = await db.scalars(
        select(Society.id)
        .join(SocietyRole, SocietyRole.society_id == Society.id)
        .where(
            SocietyRole.user_id == user_id,
            SocietyRole.role == "admin",
            SocietyRole.status == "active",
        )
        .order_by(Society.id)
        .with_for_update(of=Society)
    )
    return bool(await societies_without(db, set(societies), user_id))


async def delete_account(db: AsyncSession, user_id: UUID, today: date) -> None:
    """Remove the person's details and access. Register and request history stay, nameless."""
    user = await db.get_one(User, user_id, with_for_update=True)
    user.firebase_uid = None
    user.phone = None
    user.display_name = "Deleted user"
    user.is_active = False
    user.deleted_at = utc_now()
    for role in await db.scalars(
        select(SocietyRole).where(SocietyRole.user_id == user_id, SocietyRole.status == "active")
    ):
        role.status, role.ends_on = "ended", max(role.starts_on, today)
    await end_for_user(db, user_id)
    stays = await db.scalars(
        select(FlatUser).where(FlatUser.user_id == user_id, FlatUser.status == "active")
    )
    for stay in stays.all():
        stay.status = "ended"
        stay.ends_on = max(stay.starts_on, today)
        await close_household(db, stay, today)
    await db.execute(update(GateCode).where(GateCode.user_id == user_id).values(is_active=False))
    await db.execute(delete(PushDevice).where(PushDevice.user_id == user_id))
    await db.execute(delete(Notification).where(Notification.user_id == user_id))
