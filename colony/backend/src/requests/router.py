from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access, get_access, require
from src.requests import (
    auto_close,  # noqa: F401  (registers the periodic job)
    categories,
    service,
    views,
)
from src.requests.schemas import (
    AssignIn,
    CategoryIn,
    CategoryOut,
    CategoryPatch,
    CommentIn,
    RatingIn,
    ReopenIn,
    RequestCounts,
    RequestDetail,
    RequestIn,
    RequestStatus,
    RequestSummary,
    StatusIn,
    WorkerCategoriesIn,
    WorkerOut,
)
from src.shared.database import get_db_session
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page

router = APIRouter(prefix="/api/societies/{society_id}", tags=["requests"])


@router.get("/categories", response_model=list[CategoryOut])
async def list_categories(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[CategoryOut]:
    """Inactive ones only for the office."""
    return await categories.list_all(db, access)


@router.post("/categories", response_model=CategoryOut, status_code=201)
async def create_category(
    body: CategoryIn,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> CategoryOut:
    return await categories.create(db, access, body)


@router.patch("/categories/{category_id}", response_model=CategoryOut)
async def update_category(
    category_id: UUID,
    body: CategoryPatch,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> CategoryOut:
    return await categories.update(db, access, category_id, body)


@router.get("/workers", response_model=list[WorkerOut])
async def list_workers(
    access: Access = Depends(require("requests")), db: AsyncSession = Depends(get_db_session)
) -> list[WorkerOut]:
    """Active workers."""
    return await categories.list_workers(db, access)


@router.put("/workers/{role_id}/categories", response_model=WorkerOut)
async def set_worker_categories(
    role_id: UUID,
    body: WorkerCategoriesIn,
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> WorkerOut:
    return await categories.set_worker_categories(db, access, role_id, body.category_ids)


@router.get("/requests/counts", response_model=RequestCounts)
async def request_counts(
    access: Access = Depends(require("requests")), db: AsyncSession = Depends(get_db_session)
) -> RequestCounts:
    return await views.counts(db, access.society.id)


@router.get("/requests", response_model=Page[RequestSummary])
async def list_requests(
    view: Literal["office", "block", "jobs", "mine"],
    status: list[RequestStatus] | None = Query(default=None),
    category_id: UUID | None = None,
    overdue: bool = False,
    sort: Literal["newest", "due"] = "newest",
    before: Cursor | None = PageStart,
    limit: int = Query(default=50, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> Page[RequestSummary]:
    """office: everything (office only). block: the secretary's blocks. jobs: assigned to me.
    mine: my flats, plus common-area requests I raised. 403 when the view is not yours.
    sort=due puts the longest overdue first: use it with open statuses."""
    return await views.list_page(
        db,
        access,
        view,
        status=status,
        category_id=category_id,
        overdue=overdue,
        sort=sort,
        before=before,
        limit=limit,
    )


@router.post("/requests", response_model=RequestDetail, status_code=201)
async def create_request(
    body: RequestIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    """Residents for their own flat or a common area; the office for any flat."""
    saved_id = await service.create(db, access, body)
    return await views.detail(db, access, saved_id)


@router.get("/requests/{request_id}", response_model=RequestDetail)
async def get_request(
    request_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    return await views.detail(db, access, request_id)


@router.post("/requests/{request_id}/assign", response_model=RequestDetail)
async def assign_request(
    request_id: UUID,
    body: AssignIn,
    access: Access = Depends(require("requests")),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    await service.assign(db, access, request_id, body)
    return await views.detail(db, access, request_id)


@router.post("/requests/{request_id}/status", response_model=RequestDetail)
async def change_status(
    request_id: UUID,
    body: StatusIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    """409 request_changed when ``version`` is old; 409 status_not_allowed for a bad step."""
    await service.change_status(db, access, request_id, body)
    return await views.detail(db, access, request_id)


@router.post("/requests/{request_id}/reopen", response_model=RequestDetail)
async def reopen_request(
    request_id: UUID,
    body: ReopenIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    await service.reopen(db, access, request_id, body)
    return await views.detail(db, access, request_id)


@router.post("/requests/{request_id}/comments", response_model=RequestDetail)
async def add_comment(
    request_id: UUID,
    body: CommentIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    await service.comment(db, access, request_id, body)
    return await views.detail(db, access, request_id)


@router.put("/requests/{request_id}/rating", response_model=RequestDetail)
async def rate_request(
    request_id: UUID,
    body: RatingIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    await service.rate(db, access, request_id, body)
    return await views.detail(db, access, request_id)
