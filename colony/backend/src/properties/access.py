"""Who may do what in a society. Every society route starts from ``get_access``.

Code asks for a permission, never for a role by name, so that new roles only need a new row
in ``ROLE_PERMISSIONS``. A role that belongs to a block gives its permissions there only.
"""

from collections.abc import Callable, Collection
from dataclasses import dataclass
from typing import Literal, get_args
from uuid import UUID

from fastapi import Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, get_current_user
from src.properties.models import HOME, FlatUser, Society, SocietyRole
from src.shared.database import get_db_session
from src.shared.errors import Forbidden, NotFound

Permission = Literal[
    "settings",  # the society's details, gates, request categories
    "admins",  # add and remove anyone who works here, admins included
    "staff",  # add and remove workers and guards
    "people",  # change flats, residents and household help
    "see_people",  # flats and who lives there
    "requests",  # assign and close requests
    "see_requests",
    "gate",  # the register, and fixing entries in it
    "gate_entry",  # let visitors in and out during a shift
    "notices",
    "money",
]
ROLE_PERMISSIONS: dict[str, frozenset[Permission]] = {
    "admin": frozenset(get_args(Permission)),
    "manager": frozenset(
        {
            "staff",
            "people",
            "see_people",
            "requests",
            "see_requests",
            "gate",
            "gate_entry",
            "notices",
        }
    ),
    "accountant": frozenset({"see_people", "money"}),
    "secretary": frozenset({"see_people", "see_requests", "notices"}),
    "worker": frozenset(),
    "guard": frozenset({"gate_entry"}),
}


def roles_with(permission: Permission) -> list[str]:
    return [role for role, allowed in ROLE_PERMISSIONS.items() if permission in allowed]


@dataclass(frozen=True)
class Access:
    society: Society
    user: CurrentUser
    society_roles: tuple[SocietyRole, ...]
    homes: tuple[FlatUser, ...]
    """Flats this person owns or lives in. Working in a flat gives no access to it."""

    def can(self, permission: Permission) -> bool:
        """Anywhere in the society."""
        return any(
            r.block_id is None and permission in ROLE_PERMISSIONS[r.role]
            for r in self.society_roles
        )

    def blocks_for(self, permission: Permission) -> set[UUID]:
        """The blocks where a block role gives this permission."""
        return {
            r.block_id
            for r in self.society_roles
            if r.block_id is not None and permission in ROLE_PERMISSIONS[r.role]
        }

    def can_in(self, permission: Permission, block_id: UUID | None) -> bool:
        return self.can(permission) or block_id in self.blocks_for(permission)

    @property
    def worker_role_ids(self) -> set[UUID]:
        return {r.id for r in self.society_roles if r.role == "worker"}

    @property
    def flat_ids(self) -> set[UUID]:
        return {home.flat_id for home in self.homes}

    @property
    def approver_flat_ids(self) -> set[UUID]:
        return {home.flat_id for home in self.homes if home.approves_visitors}

    def home_in(self, flat_id: UUID) -> FlatUser | None:
        return next((home for home in self.homes if home.flat_id == flat_id), None)


async def load_access(db: AsyncSession, society_id: UUID, user: CurrentUser) -> Access:
    society = await db.get(Society, society_id)
    if society is None:
        raise NotFound("society_not_found", "Society not found")
    society_roles = (
        await db.scalars(
            select(SocietyRole).where(
                SocietyRole.society_id == society_id,
                SocietyRole.user_id == user.id,
                SocietyRole.status == "active",
            )
        )
    ).all()
    homes = (
        await db.scalars(
            select(FlatUser).where(
                FlatUser.society_id == society_id,
                FlatUser.user_id == user.id,
                FlatUser.status == "active",
                FlatUser.relation.in_(HOME),
            )
        )
    ).all()
    if not society_roles and not homes:
        raise NotFound("society_not_found", "Society not found")
    return Access(society, user, tuple(society_roles), tuple(homes))


async def get_access(
    society_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> Access:
    return await load_access(db, society_id, user)


def not_allowed() -> Forbidden:
    return Forbidden("not_allowed", "Your role does not allow this")


def require(permission: Permission, *, or_in_a_block: bool = False) -> Callable[..., Access]:
    """A route dependency. With ``or_in_a_block`` the route must check the block itself."""

    def check(access: Access = Depends(get_access)) -> Access:
        if access.can(permission) or (or_in_a_block and access.blocks_for(permission)):
            return access
        raise not_allowed()

    return check


async def user_ids_with(db: AsyncSession, society_id: UUID, permission: Permission) -> set[UUID]:
    """People who have it for the whole society, for notifications."""
    return set(
        await db.scalars(
            select(SocietyRole.user_id).where(
                SocietyRole.society_id == society_id,
                SocietyRole.status == "active",
                SocietyRole.block_id.is_(None),
                SocietyRole.role.in_(roles_with(permission)),
            )
        )
    )


async def flat_user_ids(
    db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID], *, approvers_only: bool = False
) -> set[UUID]:
    """People whose home it is, for notifications."""
    query = select(FlatUser.user_id).where(
        FlatUser.society_id == society_id,
        FlatUser.flat_id.in_(flat_ids),
        FlatUser.status == "active",
        FlatUser.relation.in_(HOME),
    )
    if approvers_only:
        query = query.where(FlatUser.approves_visitors.is_(True))
    return set(await db.scalars(query))
