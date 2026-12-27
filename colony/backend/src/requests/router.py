from datetime import datetime
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access, get_access, require_admin, require_office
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
from src.shared.schemas import Page

router = APIRouter(prefix="/api/societies/{society_id}", tags=["requests"])


@router.get("/categories", response_model=list[CategoryOut])
async def list_categories(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[CategoryOut]:
    """Inactive ones only for the office."""
    raise NotImplementedError


@router.post("/categories", response_model=CategoryOut, status_code=201)
async def create_category(
    body: CategoryIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> CategoryOut:
    raise NotImplementedError


@router.patch("/categories/{category_id}", response_model=CategoryOut)
async def update_category(
    category_id: UUID,
    body: CategoryPatch,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> CategoryOut:
    raise NotImplementedError


@router.get("/workers", response_model=list[WorkerOut])
async def list_workers(
    access: Access = Depends(require_office), db: AsyncSession = Depends(get_db_session)
) -> list[WorkerOut]:
    """Active workers."""
    raise NotImplementedError


@router.put("/workers/{membership_id}/categories", response_model=WorkerOut)
async def set_worker_categories(
    membership_id: UUID,
    body: WorkerCategoriesIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> WorkerOut:
    raise NotImplementedError


@router.get("/requests/counts", response_model=RequestCounts)
async def request_counts(
    access: Access = Depends(require_office), db: AsyncSession = Depends(get_db_session)
) -> RequestCounts:
    raise NotImplementedError


@router.get("/requests", response_model=Page[RequestSummary])
async def list_requests(
    view: Literal["office", "block", "jobs", "mine"],
    status: list[RequestStatus] | None = Query(default=None),
    category_id: UUID | None = None,
    overdue: bool = False,
    before: datetime | None = None,
    limit: int = Query(default=50, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> Page[RequestSummary]:
    """office: everything (office only). block: the secretary's blocks. jobs: assigned to me.
    mine: my flats, plus common-area requests I raised. 403 when the view is not yours."""
    raise NotImplementedError


@router.post("/requests", response_model=RequestDetail, status_code=201)
async def create_request(
    body: RequestIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    """Residents for their own flat or a common area; the office for any flat."""
    raise NotImplementedError


@router.get("/requests/{request_id}", response_model=RequestDetail)
async def get_request(
    request_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    raise NotImplementedError


@router.post("/requests/{request_id}/assign", response_model=RequestDetail)
async def assign_request(
    request_id: UUID,
    body: AssignIn,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    raise NotImplementedError


@router.post("/requests/{request_id}/status", response_model=RequestDetail)
async def change_status(
    request_id: UUID,
    body: StatusIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    """409 request_changed when ``version`` is old; 409 status_not_allowed for a bad step."""
    raise NotImplementedError


@router.post("/requests/{request_id}/reopen", response_model=RequestDetail)
async def reopen_request(
    request_id: UUID,
    body: ReopenIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    raise NotImplementedError


@router.post("/requests/{request_id}/comments", response_model=RequestDetail)
async def add_comment(
    request_id: UUID,
    body: CommentIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    raise NotImplementedError


@router.put("/requests/{request_id}/rating", response_model=RequestDetail)
async def rate_request(
    request_id: UUID,
    body: RatingIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> RequestDetail:
    raise NotImplementedError
