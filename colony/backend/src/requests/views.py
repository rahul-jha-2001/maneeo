"""Reading requests. Each list is a fixed number of queries."""

from collections import defaultdict
from datetime import datetime
from typing import Any, Literal
from uuid import UUID

from sqlalchemy import ColumnElement, Select, and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.identity.models import User
from src.properties.access import Access
from src.properties.models import Block, Flat, Membership
from src.requests import rules
from src.requests.actors import find_request, flat_history_start
from src.requests.models import (
    ServiceCategory,
    ServiceRequest,
    ServiceRequestEvent,
    ServiceRequestFile,
)
from src.requests.schemas import (
    RequestAllowed,
    RequestCounts,
    RequestDetail,
    RequestStatus,
    RequestSummary,
    TimelineItem,
)
from src.shared.errors import Forbidden
from src.shared.models import utc_now
from src.shared.paging import Cursor
from src.shared.schemas import Page, PhotoLink

View = Literal["office", "block", "jobs", "mine"]


async def list_page(
    db: AsyncSession,
    access: Access,
    view: View,
    *,
    status: list[RequestStatus] | None,
    category_id: UUID | None,
    overdue: bool,
    before: Cursor | None,
    limit: int,
) -> Page[RequestSummary]:
    now = utc_now()
    query = _summary_query().where(
        ServiceRequest.society_id == access.society.id, _scope(access, view)
    )
    if status:
        query = query.where(ServiceRequest.status.in_(status))
    if category_id:
        query = query.where(ServiceRequest.category_id == category_id)
    if overdue:
        query = query.where(_overdue(now))
    if before:
        query = query.where(before.older(ServiceRequest.created_at, ServiceRequest.id))
    query = query.order_by(ServiceRequest.created_at.desc(), ServiceRequest.id.desc())
    rows = (await db.execute(query.limit(limit + 1))).all()
    items = [RequestSummary(**_summary(row, now)) for row in rows[:limit]]
    more = len(rows) > limit
    return Page(
        items=items,
        next_before=str(Cursor(items[-1].created_at, items[-1].id)) if more else None,
    )


async def counts(db: AsyncSession, access: Access) -> RequestCounts:
    def number(condition: ColumnElement[bool]) -> ColumnElement[int]:
        return func.count().filter(condition)

    row = (
        await db.execute(
            select(
                number(ServiceRequest.status == "queued").label("queued"),
                number(ServiceRequest.status.in_(rules.IN_PROGRESS)).label("in_progress"),
                number(_overdue(utc_now())).label("overdue"),
                number(ServiceRequest.status == "done").label("done"),
            ).where(ServiceRequest.society_id == access.society.id)
        )
    ).one()
    return RequestCounts.model_validate(row)


async def detail(db: AsyncSession, access: Access, request_id: UUID) -> RequestDetail:
    request, actor = await find_request(db, access, request_id)
    now = utc_now()
    row = (await db.execute(_summary_query().where(ServiceRequest.id == request.id))).one()
    raised_by = await db.scalar(
        select(User.display_name).where(User.id == request.raised_by_user_id)
    )
    return RequestDetail(
        **_summary(row, now),
        category_id=request.category_id,
        flat_id=request.flat_id,
        assigned_to_membership_id=request.assigned_to_membership_id,
        raised_by=raised_by or "",
        description=request.description,
        rating=request.rating,
        timeline=await _timeline(db, access, request.id, internal=actor.sees_internal),
        allowed=RequestAllowed(
            assign=rules.can_assign(actor, request.status),
            statuses=rules.status_choices(actor, request.status),
            reopen=rules.can_reopen(actor, request.status, request.done_at, now),
            rate=rules.can_rate(actor, request.status),
            comment_internally=rules.can_comment_internally(actor),
        ),
    )


def _scope(access: Access, view: View) -> ColumnElement[bool]:
    allowed = {
        "office": access.is_office,
        "block": bool(access.secretary_block_ids),
        "jobs": bool(access.worker_membership_ids),
        "mine": bool(access.is_office or access.memberships or access.occupancies),
    }
    if not allowed[view]:
        raise Forbidden("not_your_view", "You cannot open this list")
    if view == "office":
        return ServiceRequest.society_id == access.society.id
    if view == "block":
        return Flat.block_id.in_(access.secretary_block_ids)
    if view == "jobs":
        return ServiceRequest.assigned_to_membership_id.in_(access.worker_membership_ids)
    mine = ServiceRequest.raised_by_user_id == access.user.id
    flats = [
        and_(ServiceRequest.flat_id == flat_id, or_(ServiceRequest.created_at >= start, mine))
        for flat_id, start in flat_history_start(access).items()
    ]
    return or_(and_(ServiceRequest.flat_id.is_(None), mine), *flats)


def _overdue(now: datetime) -> ColumnElement[bool]:
    return and_(ServiceRequest.due_at < now, ServiceRequest.status.not_in(rules.FINISHED))


def _summary_query() -> Select[*tuple[Any, ...]]:
    return (
        select(
            ServiceRequest,
            ServiceCategory.name.label("category"),
            Block.name.label("block"),
            Flat.number.label("flat_number"),
            Membership.name.label("worker_name"),
        )
        .join(ServiceCategory, ServiceCategory.id == ServiceRequest.category_id)
        .outerjoin(Flat, Flat.id == ServiceRequest.flat_id)
        .outerjoin(Block, Block.id == Flat.block_id)
        .outerjoin(Membership, Membership.id == ServiceRequest.assigned_to_membership_id)
    )


def _summary(row: Any, now: datetime) -> dict[str, Any]:
    request: ServiceRequest = row.ServiceRequest
    return {
        "id": request.id,
        "number": request.number,
        "title": request.title,
        "category": row.category,
        "place": f"{row.block}-{row.flat_number}" if row.block else request.location_note,
        "priority": request.priority,
        "status": request.status,
        "waiting_for": request.waiting_for,
        "expected_on": request.expected_on,
        "worker_name": row.worker_name,
        "due_at": request.due_at,
        "is_overdue": request.due_at < now and request.status not in rules.FINISHED,
        "created_at": request.created_at,
        "version": request.version,
    }


async def _timeline(
    db: AsyncSession, access: Access, request_id: UUID, *, internal: bool
) -> list[TimelineItem]:
    query = (
        select(ServiceRequestEvent, User.display_name, Membership.name)
        .outerjoin(User, User.id == ServiceRequestEvent.actor_user_id)
        .outerjoin(Membership, Membership.id == ServiceRequestEvent.assigned_to_membership_id)
        .where(ServiceRequestEvent.request_id == request_id)
        .order_by(ServiceRequestEvent.created_at, ServiceRequestEvent.id)
    )
    if not internal:
        query = query.where(ServiceRequestEvent.is_internal.is_(False))
    rows = (await db.execute(query)).all()
    photos = await _photos(db, access.society.id, [event.id for event, _, _ in rows])
    return [
        TimelineItem.model_validate(
            {
                "id": event.id,
                "kind": event.kind,
                "at": event.created_at,
                "by": "System" if event.actor_user_id is None else actor or "",
                "from_status": event.from_status,
                "to_status": event.to_status,
                "worker_name": worker,
                "note": event.note,
                "is_internal": event.is_internal,
                "photos": photos[event.id],
            }
        )
        for event, actor, worker in rows
    ]


async def _photos(
    db: AsyncSession, society_id: UUID, event_ids: list[UUID]
) -> defaultdict[UUID, list[PhotoLink]]:
    found: defaultdict[UUID, list[PhotoLink]] = defaultdict(list)
    rows = (
        await db.execute(
            select(ServiceRequestFile.event_id, ServiceRequestFile.file_id)
            .where(ServiceRequestFile.event_id.in_(event_ids))
            .order_by(ServiceRequestFile.file_id)
        )
    ).all()
    if rows:
        links = await files.file_links(
            db, society_id=society_id, file_ids={file_id for _, file_id in rows}
        )
        for event_id, file_id in rows:
            if file_id in links:
                found[event_id].append(PhotoLink(id=file_id, url=links[file_id]))
    return found
