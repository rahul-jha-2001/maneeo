"""Small helpers and shared status rules for gate entry, visits and the register."""

import re
import secrets
from collections.abc import Collection
from datetime import date, datetime, time, timedelta
from typing import cast
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import ColumnElement, and_, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateVisit, GateVisitFlat
from src.gate.schemas import Decision, VisitStatus
from src.identity.models import User
from src.properties.common import flat_label
from src.properties.models import Block, Flat, FlatUser, Society
from src.shared.errors import NotFound

APPROVAL_LASTS = timedelta(minutes=5)
CLOCK_SLACK = timedelta(seconds=3)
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


def expires_at(visit: GateVisit) -> datetime:
    return visit.asked_at + APPROVAL_LASTS


def is_expired(visit: GateVisit, now: datetime) -> bool:
    return now >= expires_at(visit)


def effective_status(visit: GateVisit, now: datetime) -> VisitStatus:
    if visit.status == "waiting" and is_expired(visit, now):
        return "expired"
    return cast(VisitStatus, visit.status)


def effective_decision(row: GateVisitFlat, visit: GateVisit, now: datetime) -> Decision:
    if row.decision == "pending" and is_expired(visit, now):
        return "no_response"
    return cast(Decision, row.decision)


def still_waiting_sql(now: datetime) -> ColumnElement[bool]:
    return and_(GateVisit.status == "waiting", GateVisit.asked_at > now - APPROVAL_LASTS)


def next_status(current: str, decisions: Collection[str]) -> str:
    if current in ("inside", "left", "turned_away"):
        return current
    if "approved" in decisions:
        return "approved"
    if decisions and all(d == "refused" for d in decisions):
        return "refused"
    return "waiting"


async def lock_visit(db: AsyncSession, society_id: UUID, visit_id: UUID) -> GateVisit | None:
    """Every change to a visit or its flats holds this lock."""
    visit: GateVisit | None = await db.scalar(
        select(GateVisit)
        .where(GateVisit.society_id == society_id, GateVisit.id == visit_id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    return visit


async def visit_flats(db: AsyncSession, visit_id: UUID) -> dict[UUID, GateVisitFlat]:
    rows = await db.scalars(
        select(GateVisitFlat)
        .where(GateVisitFlat.visit_id == visit_id)
        .execution_options(populate_existing=True)
    )
    return {row.flat_id: row for row in rows}


async def may_phone(
    db: AsyncSession, society: Society, visit: GateVisit, flat_id: UUID, now: datetime
) -> bool:
    """A phone call is the backup: once the time for the app is over, or when nobody who
    approves visitors for this flat has the app."""
    wait = timedelta(seconds=society.visitor_response_seconds) - CLOCK_SLACK
    if now >= visit.arrived_at + wait:
        return True
    has_app = await db.scalar(
        select(FlatUser.id)
        .join(User, User.id == FlatUser.user_id)
        .where(
            FlatUser.society_id == society.id,
            FlatUser.flat_id == flat_id,
            FlatUser.status == "active",
            FlatUser.approves_visitors,
            User.is_active,
            User.has_joined,
        )
        .limit(1)
    )
    return has_app is None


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
