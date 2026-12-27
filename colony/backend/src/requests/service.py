"""The changes people make to requests. Each one locks the row and commits."""

from datetime import datetime, timedelta
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access, office_user_ids
from src.properties.models import Flat, Membership, SocietyCounter
from src.requests import rules
from src.requests.actors import find_request
from src.requests.events import add_event, check_photos
from src.requests.models import ServiceCategory, ServiceRequest
from src.requests.notices import current_raiser, tell, worker_user
from src.requests.schemas import AssignIn, CommentIn, RatingIn, ReopenIn, RequestIn, StatusIn
from src.shared.errors import Conflict, Forbidden, NotFound, Unprocessable
from src.shared.models import utc_now


async def create(db: AsyncSession, access: Access, body: RequestIn) -> UUID:
    """Returns the id of the new request, or of the one this person already saved with it."""
    if await _saved_before(db, access, body.id):
        return body.id
    if not (access.is_office or access.memberships or access.occupancies):
        raise Forbidden("not_allowed", "You cannot raise requests here")
    await _check_place(db, access, body)
    category = await _usable_category(db, access.society.id, body.category_id)
    photos = await check_photos(db, access.society.id, access.user.id, body.photo_ids)
    request = ServiceRequest(
        id=body.id,
        society_id=access.society.id,
        flat_id=body.flat_id,
        location_note=body.location_note,
        category_id=category.id,
        raised_by_user_id=access.user.id,
        title=body.title,
        description=body.description,
        priority=body.priority,
        due_at=_due_at(category, body.priority, utc_now()),
    )
    try:
        async with db.begin_nested():
            request.number = await _next_number(db, access.society.id)
            db.add(request)
            await db.flush()
    except IntegrityError:
        # The same id arrived again while the first one was being saved.
        if await _saved_before(db, access, body.id):
            return body.id
        raise
    await add_event(db, request, "created", access.user.id, to_status="queued", photo_ids=photos)
    office = await office_user_ids(db, access.society.id)
    await tell(db, request, "created", office, actor_user_id=access.user.id)
    await db.commit()
    return request.id


async def assign(db: AsyncSession, access: Access, request_id: UUID, body: AssignIn) -> None:
    request, actor = await find_request(db, access, request_id, lock=True)
    _check_version(request, body.version)
    if not rules.can_assign(actor, request.status):
        raise _bad_step()
    worker = await db.scalar(
        select(Membership).where(
            Membership.society_id == access.society.id,
            Membership.id == body.membership_id,
            Membership.role == "worker",
            Membership.status == "active",
        )
    )
    if worker is None:
        raise NotFound("worker_not_found", "Worker not found")
    before = request.status
    if before == "queued" or request.assigned_to_membership_id != worker.id:
        request.status = "assigned"
        request.waiting_for = None
        request.expected_on = None
    request.assigned_to_membership_id = worker.id
    request.version += 1
    await add_event(
        db,
        request,
        "assigned",
        access.user.id,
        from_status=before,
        to_status=request.status,
        assigned_to_membership_id=worker.id,
        note=body.note,
    )
    recipients = await current_raiser(db, request) | await worker_user(db, request)
    await tell(db, request, "assigned", recipients, actor_user_id=access.user.id)
    await db.commit()


async def change_status(db: AsyncSession, access: Access, request_id: UUID, body: StatusIn) -> None:
    request, actor = await find_request(db, access, request_id, lock=True)
    _check_version(request, body.version)
    if body.status not in rules.status_choices(actor, request.status):
        if body.status in rules.status_choices(rules.ANYONE, request.status):
            raise _not_yours()
        raise _bad_step()
    waiting = body.status == "waiting"
    if waiting != (body.waiting_for is not None):
        raise Unprocessable("waiting_reason", "Say what you are waiting for, only when waiting")
    photos = await check_photos(db, access.society.id, access.user.id, body.photo_ids)
    before = request.status
    request.status = body.status
    request.waiting_for = body.waiting_for
    request.expected_on = body.expected_on if waiting else None
    if body.status == "done":
        request.done_at = utc_now()
    if body.status == "closed":
        request.closed_at = utc_now()
    request.version += 1
    await add_event(
        db,
        request,
        "status",
        access.user.id,
        from_status=before,
        to_status=body.status,
        note=body.note,
        photo_ids=photos,
    )
    raiser = await current_raiser(db, request)
    await tell(db, request, body.status, raiser, actor_user_id=access.user.id)
    await db.commit()


async def reopen(db: AsyncSession, access: Access, request_id: UUID, body: ReopenIn) -> None:
    request, actor = await find_request(db, access, request_id, lock=True)
    _check_version(request, body.version)
    if not rules.may_reopen(actor):
        raise _not_yours()
    if request.status not in ("done", "closed"):
        raise _bad_step()
    now = utc_now()
    if not rules.can_reopen(actor, request.status, request.done_at, now):
        raise Conflict("reopen_too_late", "It is too late to reopen. Raise a new request")
    category = await db.get_one(ServiceCategory, request.category_id)
    before = request.status
    request.status = "queued"
    request.assigned_to_membership_id = None
    request.done_at = None
    request.closed_at = None
    request.due_at = _due_at(category, request.priority, now)
    request.reopened_count += 1
    request.version += 1
    await add_event(
        db,
        request,
        "reopened",
        access.user.id,
        from_status=before,
        to_status="queued",
        note=body.note,
    )
    office = await office_user_ids(db, access.society.id)
    await tell(db, request, "reopened", office, actor_user_id=access.user.id)
    await db.commit()


async def comment(db: AsyncSession, access: Access, request_id: UUID, body: CommentIn) -> None:
    request, actor = await find_request(db, access, request_id, lock=True)
    if body.is_internal and not rules.can_comment_internally(actor):
        raise Forbidden("office_only", "Only the office can write internal notes")
    photos = await check_photos(db, access.society.id, access.user.id, body.photo_ids)
    request.version += 1
    await add_event(
        db,
        request,
        "comment",
        access.user.id,
        note=body.note,
        is_internal=body.is_internal,
        photo_ids=photos,
    )
    recipients = await office_user_ids(db, access.society.id) | await worker_user(db, request)
    if body.is_internal:
        recipients.discard(request.raised_by_user_id)
    else:
        recipients |= await current_raiser(db, request)
    await tell(db, request, "comment", recipients, actor_user_id=access.user.id)
    await db.commit()


async def rate(db: AsyncSession, access: Access, request_id: UUID, body: RatingIn) -> None:
    request, actor = await find_request(db, access, request_id, lock=True)
    if not actor.raiser:
        raise _not_yours()
    if not rules.can_rate(actor, request.status):
        raise _bad_step()
    request.rating = body.rating
    request.version += 1
    await add_event(db, request, "rated", access.user.id, note=f"{body.rating}/5")
    await db.commit()


def _check_version(request: ServiceRequest, version: int) -> None:
    if request.version != version:
        raise Conflict("request_changed", "Someone else changed this. Load it again")


def _bad_step() -> Conflict:
    return Conflict("status_not_allowed", "This cannot be done now")


def _not_yours() -> Forbidden:
    return Forbidden("not_allowed", "You cannot do this")


def _due_at(category: ServiceCategory, priority: str, now: datetime) -> datetime:
    target = timedelta(hours=category.target_hours)
    return now + (target / 2 if priority == "urgent" else target)


async def _saved_before(db: AsyncSession, access: Access, request_id: UUID) -> bool:
    saved = await db.get(ServiceRequest, request_id)
    if saved is None:
        return False
    if saved.society_id != access.society.id or saved.raised_by_user_id != access.user.id:
        raise Conflict("id_taken", "This id is already used")
    return True


async def _check_place(db: AsyncSession, access: Access, body: RequestIn) -> None:
    if body.flat_id is None:
        if body.location_note is None:
            raise Unprocessable("place_required", "Say where the problem is")
        return
    flat = await db.scalar(
        select(Flat.id).where(Flat.society_id == access.society.id, Flat.id == body.flat_id)
    )
    if flat is None or not (access.is_office or flat in access.flat_ids):
        raise NotFound("flat_not_found", "Flat not found")


async def _usable_category(
    db: AsyncSession, society_id: UUID, category_id: UUID
) -> ServiceCategory:
    category = await db.scalar(
        select(ServiceCategory).where(
            ServiceCategory.society_id == society_id, ServiceCategory.id == category_id
        )
    )
    if category is None:
        raise NotFound("category_not_found", "Category not found")
    if not category.is_active:
        raise Unprocessable("category_inactive", "This category is not in use")
    return category


async def _next_number(db: AsyncSession, society_id: UUID) -> int:
    """The upsert keeps the counter row locked until commit, so numbers never repeat."""
    statement = insert(SocietyCounter).values(society_id=society_id, name="request", last_value=1)
    return (
        await db.execute(
            statement.on_conflict_do_update(
                index_elements=[SocietyCounter.society_id, SocietyCounter.name],
                set_={"last_value": SocietyCounter.last_value + 1},
            ).returning(SocietyCounter.last_value)
        )
    ).scalar_one()
