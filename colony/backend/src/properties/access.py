"""Who may do what in a society. Every society route starts from ``get_access``."""

from dataclasses import dataclass
from uuid import UUID

from fastapi import Depends
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, get_current_user
from src.properties.models import Membership, Occupancy, OrganizationMember, Society
from src.shared.database import get_db_session
from src.shared.errors import Forbidden, NotFound


@dataclass(frozen=True)
class Access:
    society: Society
    user: CurrentUser
    org_role: str | None
    memberships: tuple[Membership, ...]
    occupancies: tuple[Occupancy, ...]

    @property
    def roles(self) -> set[str]:
        return {m.role for m in self.memberships}

    @property
    def is_admin(self) -> bool:
        return self.org_role == "owner" or "admin" in self.roles

    @property
    def is_office(self) -> bool:
        """Admin or manager, or the builder's owner."""
        return self.is_admin or "manager" in self.roles

    @property
    def secretary_block_ids(self) -> set[UUID]:
        return {m.block_id for m in self.memberships if m.block_id is not None}

    @property
    def worker_membership_ids(self) -> set[UUID]:
        return {m.id for m in self.memberships if m.role == "worker"}

    @property
    def flat_ids(self) -> set[UUID]:
        return {o.flat_id for o in self.occupancies}

    @property
    def approver_flat_ids(self) -> set[UUID]:
        return {o.flat_id for o in self.occupancies if o.approves_visitors}

    def occupancy_for(self, flat_id: UUID) -> Occupancy | None:
        return next((o for o in self.occupancies if o.flat_id == flat_id), None)


async def load_access(db: AsyncSession, society_id: UUID, user: CurrentUser) -> Access:
    society = await db.get(Society, society_id)
    if society is None:
        raise NotFound("society_not_found", "Society not found")
    org_role = None
    if society.organization_id is not None:
        org_role = await db.scalar(
            select(OrganizationMember.role).where(
                OrganizationMember.organization_id == society.organization_id,
                OrganizationMember.user_id == user.id,
                OrganizationMember.status == "active",
            )
        )
    memberships = (
        await db.scalars(
            select(Membership).where(
                Membership.society_id == society_id,
                Membership.user_id == user.id,
                Membership.status == "active",
            )
        )
    ).all()
    occupancies = (
        await db.scalars(
            select(Occupancy).where(
                Occupancy.society_id == society_id,
                Occupancy.user_id == user.id,
                Occupancy.status == "active",
            )
        )
    ).all()
    if org_role is None and not memberships and not occupancies:
        raise NotFound("society_not_found", "Society not found")
    return Access(society, user, org_role, tuple(memberships), tuple(occupancies))


async def get_access(
    society_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> Access:
    return await load_access(db, society_id, user)


def require_admin(access: Access = Depends(get_access)) -> Access:
    if not access.is_admin:
        raise Forbidden("admin_only", "Only an admin can do this")
    return access


def require_office(access: Access = Depends(get_access)) -> Access:
    if not access.is_office:
        raise Forbidden("office_only", "Only the office can do this")
    return access


async def office_user_ids(db: AsyncSession, society_id: UUID) -> set[UUID]:
    """Active admins and managers, for notifications."""
    rows = await db.scalars(
        select(Membership.user_id).where(
            Membership.society_id == society_id,
            Membership.status == "active",
            or_(Membership.role == "admin", Membership.role == "manager"),
            Membership.user_id.is_not(None),
        )
    )
    return {user_id for user_id in rows if user_id is not None}


async def flat_user_ids(
    db: AsyncSession, society_id: UUID, flat_id: UUID, *, approvers_only: bool = False
) -> set[UUID]:
    """Active people of a flat, for notifications."""
    query = select(Occupancy.user_id).where(
        Occupancy.society_id == society_id,
        Occupancy.flat_id == flat_id,
        Occupancy.status == "active",
        Occupancy.user_id.is_not(None),
    )
    if approvers_only:
        query = query.where(Occupancy.approves_visitors.is_(True))
    return {user_id for user_id in await db.scalars(query) if user_id is not None}
