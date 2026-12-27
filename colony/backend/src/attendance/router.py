from datetime import date
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from src.attendance import service
from src.attendance.schemas import AttendanceIn, AttendanceRow, AttendanceTotal
from src.properties.access import Access, require
from src.shared.database import get_db_session

router = APIRouter(prefix="/api/societies/{society_id}/attendance", tags=["attendance"])


@router.get("", response_model=list[AttendanceRow])
async def list_day(
    day: date | None = None,
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> list[AttendanceRow]:
    """Everyone who had a job that day, marked or not. Today by default."""
    return await service.day_rows(db, access, day)


@router.get("/month", response_model=list[AttendanceTotal])
async def list_month(
    month: str | None = Query(default=None, pattern=r"^20\d\d-(0[1-9]|1[0-2])$"),
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> list[AttendanceTotal]:
    return await service.month_rows(db, access, month)


@router.put("/{role_id}/{day}", response_model=AttendanceRow)
async def save_day(
    role_id: UUID,
    day: date,
    body: AttendanceIn,
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> AttendanceRow:
    row = await service.save(db, access, role_id, day, body)
    await db.commit()
    return row
