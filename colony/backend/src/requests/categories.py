"""Service categories and which workers do which."""

from collections import defaultdict
from uuid import UUID

from sqlalchemy import delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.access import Access
from src.properties.models import SocietyRole
from src.requests.models import ServiceCategory, ServiceRequest, WorkerCategory
from src.requests.rules import IN_PROGRESS
from src.requests.schemas import CategoryIn, CategoryOut, CategoryPatch, WorkerOut
from src.shared.audit import record_audit
from src.shared.errors import Conflict, NotFound


async def list_all(db: AsyncSession, access: Access) -> list[CategoryOut]:
    query = select(ServiceCategory).where(ServiceCategory.society_id == access.society.id)
    if not access.can("requests"):
        query = query.where(ServiceCategory.is_active.is_(True))
    rows = await db.scalars(query.order_by(ServiceCategory.name))
    return [CategoryOut.model_validate(row) for row in rows]


async def create(db: AsyncSession, access: Access, body: CategoryIn) -> CategoryOut:
    category = ServiceCategory(society_id=access.society.id, **body.model_dump())
    db.add(category)
    return await _save(db, access, category, "category.created", list(body.model_fields_set))


async def update(
    db: AsyncSession, access: Access, category_id: UUID, body: CategoryPatch
) -> CategoryOut:
    category = await db.scalar(
        select(ServiceCategory)
        .where(ServiceCategory.society_id == access.society.id, ServiceCategory.id == category_id)
        .with_for_update()
    )
    if category is None:
        raise NotFound("category_not_found", "Category not found")
    changes = body.model_dump(exclude_none=True)
    for field, value in changes.items():
        setattr(category, field, value)
    return await _save(db, access, category, "category.updated", list(changes))


async def _save(
    db: AsyncSession,
    access: Access,
    category: ServiceCategory,
    action: str,
    fields: list[str],
) -> CategoryOut:
    try:
        await db.flush()
    except IntegrityError as error:
        raise Conflict("category_exists", "A category with this name already exists") from error
    _audit(db, access, action, "service_category", category.id, {"fields": sorted(fields)})
    await db.commit()
    return CategoryOut.model_validate(category)


async def list_workers(
    db: AsyncSession, access: Access, role_id: UUID | None = None
) -> list[WorkerOut]:
    society_id = access.society.id
    query = (
        select(SocietyRole.id, SocietyRole.user_id, User.display_name)
        .join(User, User.id == SocietyRole.user_id)
        .where(
            SocietyRole.society_id == society_id,
            SocietyRole.role == "worker",
            SocietyRole.status == "active",
            User.has_joined,  # otherwise they would never see the job
        )
    )
    if role_id:
        query = query.where(SocietyRole.id == role_id)
    workers = (await db.execute(query.order_by(User.display_name))).all()
    skills: defaultdict[UUID, list[UUID]] = defaultdict(list)
    for worker_id, category_id in await db.execute(
        select(WorkerCategory.role_id, WorkerCategory.category_id).where(
            WorkerCategory.society_id == society_id
        )
    ):
        skills[worker_id].append(category_id)
    open_jobs: dict[UUID, int] = {}
    for assignee, total in await db.execute(
        select(ServiceRequest.assigned_to_role_id, func.count())
        .where(ServiceRequest.society_id == society_id, ServiceRequest.status.in_(IN_PROGRESS))
        .group_by(ServiceRequest.assigned_to_role_id)
    ):
        if assignee is not None:
            open_jobs[assignee] = total
    return [
        WorkerOut(
            role_id=worker_id,
            user_id=user_id,
            name=name,
            category_ids=sorted(skills[worker_id]),
            open_jobs=open_jobs.get(worker_id, 0),
        )
        for worker_id, user_id, name in workers
    ]


async def set_worker_categories(
    db: AsyncSession, access: Access, role_id: UUID, category_ids: list[UUID]
) -> WorkerOut:
    society_id = access.society.id
    worker = await db.scalar(
        select(SocietyRole.id)
        .join(User, User.id == SocietyRole.user_id)
        .where(
            SocietyRole.society_id == society_id,
            SocietyRole.id == role_id,
            SocietyRole.role == "worker",
            SocietyRole.status == "active",
            User.has_joined,
        )
        .with_for_update(of=SocietyRole)
    )
    if worker is None:
        raise NotFound("worker_not_found", "Worker not found")
    wanted = set(category_ids)
    known = set(
        await db.scalars(
            select(ServiceCategory.id).where(
                ServiceCategory.society_id == society_id, ServiceCategory.id.in_(wanted)
            )
        )
    )
    if wanted - known:
        raise NotFound("category_not_found", "Category not found")
    await db.execute(delete(WorkerCategory).where(WorkerCategory.role_id == worker))
    db.add_all(
        WorkerCategory(society_id=society_id, role_id=worker, category_id=category_id)
        for category_id in wanted
    )
    _audit(
        db,
        access,
        "worker.categories_set",
        "society_role",
        worker,
        {"category_ids": sorted(str(category_id) for category_id in wanted)},
    )
    await db.commit()
    return (await list_workers(db, access, worker))[0]


def _audit(
    db: AsyncSession,
    access: Access,
    action: str,
    entity_type: str,
    entity_id: UUID,
    details: dict[str, list[str]],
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
