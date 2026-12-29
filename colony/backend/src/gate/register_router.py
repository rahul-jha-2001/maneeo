from datetime import date, datetime
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate import export, register
from src.gate.schemas import (
    CorrectionIn,
    GateToday,
    RegisterDetail,
    RegisterRow,
    VisitKind,
)
from src.properties.access import Access, require
from src.shared.database import get_db_session
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page

router = APIRouter(prefix="/register", tags=["gate"])


@router.get("/today", response_model=GateToday)
async def register_today(
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> GateToday:
    return await register.today_numbers(db, access.society)


@router.get("/export")
async def export_register(
    start: date,
    end: date,
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    """CSV, at most 92 days, society's local dates. Audited."""
    content = await export.export_csv(db, access, start, end)
    return Response(
        content,
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": f'attachment; filename="gate-register-{start}-{end}.csv"'},
    )


@router.get("", response_model=Page[RegisterRow])
async def list_register(
    start: datetime | None = None,
    end: datetime | None = None,
    before: Cursor | None = PageStart,
    flat_id: UUID | None = None,
    kind: VisitKind | None = None,
    flagged: bool = False,
    q: str | None = Query(default=None, max_length=60),
    limit: int = Query(default=50, ge=1, le=100),
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> Page[RegisterRow]:
    """``q`` matches visitor name, vehicle number or company. ``end`` itself is not included."""
    return await register.list_rows(
        db,
        access,
        start=start,
        end=end,
        before=before,
        flat_id=flat_id,
        kind=kind,
        flagged=flagged,
        q=q,
        limit=limit,
    )


@router.get("/{visit_id}", response_model=RegisterDetail)
async def get_register_entry(
    visit_id: UUID,
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> RegisterDetail:
    return await register.detail(db, access, visit_id)


@router.post("/{visit_id}/corrections", response_model=RegisterDetail, status_code=201)
async def add_correction(
    visit_id: UUID,
    body: CorrectionIn,
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> RegisterDetail:
    return await register.correct(db, access, visit_id, body)
