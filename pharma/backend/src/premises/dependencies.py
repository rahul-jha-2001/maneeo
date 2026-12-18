from dataclasses import dataclass
from typing import Literal, cast
from uuid import UUID

from fastapi import Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.premises.models import Membership, Premises
from src.shared.database import get_db_session
from src.shared.errors import Forbidden, NotFound


@dataclass(frozen=True)
class PremisesContext:
    premises: Premises
    user: AuthenticatedUser
    role: Literal["owner", "staff"]

    @property
    def actor(self) -> str:
        return f"user:{self.user.id}"


async def get_premises_context(
    premises_id: UUID,
    user: AuthenticatedUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> PremisesContext:
    stmt = (
        select(Premises, Membership.role)
        .join(Membership, Membership.premises_id == Premises.id)
        .where(
            Premises.id == premises_id,
            Premises.closed_at.is_(None),
            Membership.user_id == user.id,
            Membership.status == "active",
        )
    )
    row = (await db.execute(stmt)).first()
    if row is None:
        raise NotFound("premises_not_found", "Premises not found")
    premises, role = row
    return PremisesContext(
        premises=premises,
        user=user,
        role=cast(Literal["owner", "staff"], role),
    )


def require_owner(
    ctx: PremisesContext = Depends(get_premises_context),
) -> PremisesContext:
    if ctx.role != "owner":
        raise Forbidden("owner_only", "Only the premises owner can perform this action")
    return ctx
