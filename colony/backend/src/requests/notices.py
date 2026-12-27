"""Who is told about a request, and in what words."""

from collections.abc import Iterable
from typing import Any
from uuid import UUID
from zoneinfo import ZoneInfo

from sqlalchemy import select, union
from sqlalchemy.ext.asyncio import AsyncSession

from src.notifications.service import Message, Text, notify
from src.properties.access import flat_user_ids, user_ids_with
from src.properties.models import HOME, FlatUser, Society, SocietyRole
from src.requests.models import ServiceRequest

_TITLES: dict[str, tuple[str, str]] = {
    "created": ("New request", "नया अनुरोध"),
    "assigned": ("Request assigned", "अनुरोध सौंपा गया"),
    "reopened": ("Request reopened", "अनुरोध फिर खोला गया"),
    "comment": ("New comment", "नई टिप्पणी"),
    "visited": ("Worker has visited", "कर्मचारी आ चुका है"),
    "waiting": ("Work is waiting", "काम रुका हुआ है"),
    "done": ("Work is done", "काम पूरा हुआ"),
    "closed": ("Request closed", "अनुरोध बंद हुआ"),
    "cancelled": ("Request cancelled", "अनुरोध रद्द हुआ"),
}


async def _current_raiser(db: AsyncSession, request: ServiceRequest) -> set[UUID]:
    """The raiser, unless they no longer have access to the request."""
    society_id, user_id = request.society_id, request.raised_by_user_id
    if request.flat_id is not None:
        current = await flat_user_ids(db, society_id, [request.flat_id])
        current |= await user_ids_with(db, society_id, "requests")
        return {user_id} & current
    links = union(
        select(SocietyRole.user_id).where(
            SocietyRole.society_id == society_id, SocietyRole.status == "active"
        ),
        select(FlatUser.user_id).where(
            FlatUser.society_id == society_id,
            FlatUser.status == "active",
            FlatUser.relation.in_(HOME),
        ),
    )
    return {user_id} & set(await db.scalars(links))


async def followers(db: AsyncSession, request: ServiceRequest) -> set[UUID]:
    """Who waits for news: the raiser, and when the office logged it for a flat (someone
    phoned or walked in), the people of that flat, so they need not call again to ask."""
    raiser = await _current_raiser(db, request)
    if request.flat_id is None or not raiser:
        return raiser
    society = await db.get_one(Society, request.society_id)
    raised_on = request.created_at.astimezone(ZoneInfo(society.timezone)).date()
    people = select(FlatUser.user_id).where(
        FlatUser.society_id == request.society_id,
        FlatUser.flat_id == request.flat_id,
        FlatUser.status == "active",
        FlatUser.relation.in_(HOME),
    )
    if raiser & set(await db.scalars(people)):
        return raiser
    # Someone who moved in later may not see the request, so must not hear of it either.
    current = await db.scalars(people.where(FlatUser.starts_on <= raised_on))
    return raiser | set(current)


async def worker_user(db: AsyncSession, request: ServiceRequest) -> set[UUID]:
    if request.assigned_to_role_id is None:
        return set()
    user_id = await db.scalar(
        select(SocietyRole.user_id).where(
            SocietyRole.society_id == request.society_id,
            SocietyRole.id == request.assigned_to_role_id,
            SocietyRole.status == "active",
        )
    )
    return {user_id} if user_id else set()


async def tell(
    db: AsyncSession,
    request: ServiceRequest,
    what: str,
    user_ids: Iterable[UUID],
    *,
    actor_user_id: UUID | None,
) -> None:
    english, hindi = _TITLES[what]
    body = f"#{request.number}: {request.title}"
    link: dict[str, Any] = {
        "screen": "request",
        "society_id": str(request.society_id),
        "id": str(request.id),
    }
    await notify(
        db,
        society_id=request.society_id,
        user_ids=set(user_ids) - {actor_user_id},
        kind=f"request_{what}",
        message=Message(en=Text(english, body), hi=Text(hindi, body)),
        link=link,
    )
