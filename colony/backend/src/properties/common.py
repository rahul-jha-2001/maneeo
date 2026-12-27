from collections.abc import Collection
from datetime import date, datetime
from uuid import UUID
from zoneinfo import ZoneInfo

from psycopg.errors import UniqueViolation
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.access import Access
from src.properties.models import Society
from src.shared.audit import record_audit
from src.shared.errors import Conflict


async def flush_unique(db: AsyncSession, code: str, message: str) -> None:
    try:
        await db.flush()
    except IntegrityError as error:
        if not isinstance(error.orig, UniqueViolation):
            raise
        raise Conflict(code, message) from None


async def account_ids(db: AsyncSession, phones: Collection[str]) -> dict[str, UUID]:
    """The user id behind each phone number that already has an account."""
    if not phones:
        return {}
    rows = await db.execute(select(User.phone, User.id).where(User.phone.in_(phones)))
    return {row.phone: row.id for row in rows}


def society_today(society: Society) -> date:
    return datetime.now(ZoneInfo(society.timezone)).date()


def audit(
    db: AsyncSession,
    access: Access,
    action: str,
    entity_type: str,
    entity_id: UUID,
    **details: object,
) -> None:
    record_audit(
        db,
        action=action,
        entity_type=entity_type,
        entity_id=entity_id,
        actor_user_id=access.user.id,
        society_id=access.society.id,
        details=details,
    )
