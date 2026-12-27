"""Small helpers shared by the gate rules."""

import re
import secrets
from collections.abc import Collection
from datetime import date, datetime, time
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.common import flat_label
from src.properties.models import Block, Flat, Society, SocietyRole
from src.properties.schemas import PersonRef
from src.shared.errors import NotFound

_VEHICLE_SEPARATORS = re.compile(r"[\s\-]+")


def zone(society: Society) -> ZoneInfo:
    return ZoneInfo(society.timezone)


def day_start(society: Society, day: date) -> datetime:
    return datetime.combine(day, time.min, zone(society))


def today(society: Society) -> date:
    return datetime.now(zone(society)).date()


def vehicle_number(raw: str | None) -> str | None:
    return _VEHICLE_SEPARATORS.sub("", raw).upper() or None if raw else None


def new_code(digits: int) -> str:
    return f"{secrets.randbelow(10**digits):0{digits}d}"


def natural_key(value: str) -> list[str | int]:
    """2 sorts before 10."""
    return [int(part) if part.isdigit() else part.lower() for part in re.split(r"(\d+)", value)]


async def flat_labels(
    db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID] | None = None
) -> dict[UUID, str]:
    """Label per flat, in display order. ``None`` means every flat in use."""
    query = (
        select(Flat.id, Block.name, Flat.number, Block.sort_order)
        .outerjoin(Block, Block.id == Flat.block_id)
        .where(Flat.society_id == society_id)
    )
    query = query.where(Flat.is_active if flat_ids is None else Flat.id.in_(flat_ids))
    rows = sorted(
        (await db.execute(query)).all(), key=lambda r: (r[3] or 0, r[1] or "", natural_key(r[2]))
    )
    return {flat_id: flat_label(block, number) for flat_id, block, number, _ in rows}


async def require_flats(db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID]) -> None:
    found = set(
        await db.scalars(
            select(Flat.id).where(Flat.society_id == society_id, Flat.id.in_(flat_ids))
        )
    )
    if set(flat_ids) - found:
        raise NotFound("flat_not_found", "Flat not found")


async def user_names(db: AsyncSession, user_ids: Collection[UUID | None]) -> dict[UUID, str]:
    wanted = {i for i in user_ids if i is not None}
    if not wanted:
        return {}
    rows = await db.execute(select(User.id, User.display_name).where(User.id.in_(wanted)))
    return {row.id: row.display_name for row in rows}


async def guards(db: AsyncSession, role_ids: Collection[UUID]) -> dict[UUID, PersonRef]:
    """The person behind each guard's role."""
    if not role_ids:
        return {}
    rows = await db.execute(
        select(SocietyRole.id, User.id, User.display_name)
        .join(User, User.id == SocietyRole.user_id)
        .where(SocietyRole.id.in_(role_ids))
    )
    return {role_id: PersonRef(id=user_id, name=name) for role_id, user_id, name in rows}
