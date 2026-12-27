from datetime import date, datetime
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate import (
    daily_help,
    devices,
    export,
    passes,
    register,
    retention,  # noqa: F401  (registers the periodic job)
    shifts,
    sync,
    visits,
)
from src.gate.dependencies import GatePhone, get_gate_phone
from src.gate.schemas import (
    CallNumber,
    CallNumberIn,
    CheckIn,
    CorrectionIn,
    DailyHelpIn,
    DailyHelpOut,
    DailyHelpPatch,
    DecisionIn,
    DeviceGap,
    EnrolIn,
    EnrolOut,
    GateData,
    GateDeviceCreated,
    GateDeviceIn,
    GateDeviceOut,
    GateIn,
    GateOut,
    GateToday,
    PassIn,
    PassOut,
    RegisterDetail,
    RegisterRow,
    ShiftEnd,
    ShiftIn,
    ShiftOut,
    SyncIn,
    SyncOut,
    VisitKind,
    VisitOut,
)
from src.properties.access import Access, get_access, require
from src.shared.database import get_db_session
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page

router = APIRouter(prefix="/api", tags=["gate"])


@router.post("/gate/enrol", response_model=EnrolOut)
async def enrol_gate_phone(
    body: EnrolIn,
    db: AsyncSession = Depends(get_db_session),
) -> EnrolOut:
    """Exchange the one-time code for this phone's token."""
    return await devices.enrol(db, body)


@router.get("/gate/data", response_model=GateData)
async def get_gate_data(
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> GateData:
    """Also updates last_seen_at."""
    return await devices.gate_data(db, phone)


@router.post("/gate/shifts", response_model=ShiftOut, status_code=201)
async def start_shift(
    body: ShiftIn,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> ShiftOut:
    """Ends any open shift on this phone first. 401 wrong_pin; 429 pin_locked after 5 wrong PINs."""
    return await shifts.start(db, phone, body)


@router.post("/gate/shifts/{shift_id}/end", response_model=ShiftOut)
async def end_shift(
    shift_id: UUID,
    body: ShiftEnd,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> ShiftOut:
    return await shifts.end(db, phone, shift_id, body.ended_at)


@router.get("/gate/shifts/{shift_id}/visits", response_model=list[VisitOut])
async def list_shift_visits(
    shift_id: UUID,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> list[VisitOut]:
    """Visits the running shift on this phone recorded something for, newest first."""
    return await visits.list_for_shift(db, phone, shift_id)


@router.post("/gate/sync", response_model=SyncOut)
async def sync_events(
    body: SyncIn,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> SyncOut:
    """Saves events in order. Each has its own result, so one bad event never blocks the rest."""
    return await sync.sync(db, phone, body)


@router.get("/gate/visits", response_model=list[VisitOut])
async def list_gate_visits(
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> list[VisitOut]:
    """Waiting, approved and inside visits, plus any that finished in the last hour."""
    return await visits.list_for_gate(db, phone)


@router.post("/gate/visits/{visit_id}/photo", response_model=VisitOut)
async def add_visit_photo(
    visit_id: UUID,
    file: UploadFile,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """One photo per visit; sending it again changes nothing."""
    data = await file.read(visits.max_photo_bytes() + 1)
    return await visits.add_photo(db, phone, visit_id, data)


@router.post("/gate/call-number", response_model=CallNumber)
async def get_call_number(
    body: CallNumberIn,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> CallNumber:
    """The number of a flat's first approver. Every look-up is audited."""
    return await devices.call_number(db, phone, body)


@router.get("/societies/{society_id}/gates", response_model=list[GateOut])
async def list_gates(
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> list[GateOut]:
    return await devices.list_gates(db, access)


@router.post("/societies/{society_id}/gates", response_model=GateOut, status_code=201)
async def create_gate(
    body: GateIn,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> GateOut:
    return await devices.create_gate(db, access, body)


@router.get("/societies/{society_id}/gate-devices", response_model=list[GateDeviceOut])
async def list_gate_devices(
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> list[GateDeviceOut]:
    return await devices.list_devices(db, access)


@router.post(
    "/societies/{society_id}/gate-devices", response_model=GateDeviceCreated, status_code=201
)
async def create_gate_device(
    body: GateDeviceIn,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> GateDeviceCreated:
    return await devices.create_device(db, access, body)


@router.post(
    "/societies/{society_id}/gate-devices/{device_id}/revoke", response_model=GateDeviceOut
)
async def revoke_gate_device(
    device_id: UUID,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> GateDeviceOut:
    return await devices.revoke_device(db, access, device_id)


@router.get("/societies/{society_id}/visits", response_model=Page[VisitOut])
async def list_my_visits(
    before: Cursor | None = PageStart,
    limit: int = Query(default=30, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> Page[VisitOut]:
    """Visits to flats I am active in, only since I joined the flat."""
    return await visits.list_mine(db, access, before, limit)


@router.get("/societies/{society_id}/visits/{visit_id}", response_model=VisitOut)
async def get_my_visit(
    visit_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await visits.get_mine(db, access, visit_id)


@router.post("/societies/{society_id}/visits/{visit_id}/decision", response_model=VisitOut)
async def decide_visit(
    visit_id: UUID,
    body: DecisionIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """The first answer counts. 409 already_answered (details.decided_by, details.decision)."""
    return await visits.decide(db, access, visit_id, body)


@router.post("/societies/{society_id}/visits/{visit_id}/check", response_model=VisitOut)
async def check_visit(
    visit_id: UUID,
    body: CheckIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """After a phone approval: was this your visitor? A dispute notifies the office."""
    return await visits.check(db, access, visit_id, body)


@router.get("/societies/{society_id}/passes", response_model=list[PassOut])
async def list_passes(
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> list[PassOut]:
    """Passes of my flats from the last 30 days."""
    return await passes.list_mine(db, access)


@router.post("/societies/{society_id}/passes", response_model=PassOut, status_code=201)
async def create_pass(
    body: PassIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PassOut:
    """Someone who approves visitors for the flat."""
    return await passes.create(db, access, body)


@router.post("/societies/{society_id}/passes/{pass_id}/cancel", response_model=PassOut)
async def cancel_pass(
    pass_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PassOut:
    return await passes.cancel(db, access, pass_id)


@router.get("/societies/{society_id}/daily-help", response_model=list[DailyHelpOut])
async def list_daily_help(
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> list[DailyHelpOut]:
    """Office: all. Residents: those who work in their flats."""
    return await daily_help.list_for(db, access)


@router.post("/societies/{society_id}/daily-help", response_model=DailyHelpOut, status_code=201)
async def create_daily_help(
    body: DailyHelpIn,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> DailyHelpOut:
    return await daily_help.create(db, access, body)


@router.patch("/societies/{society_id}/daily-help/{daily_help_id}", response_model=DailyHelpOut)
async def update_daily_help(
    daily_help_id: UUID,
    body: DailyHelpPatch,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> DailyHelpOut:
    return await daily_help.update_one(db, access, daily_help_id, body)


@router.get("/societies/{society_id}/register/today", response_model=GateToday)
async def register_today(
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> GateToday:
    return await register.today_numbers(db, access.society)


@router.get("/societies/{society_id}/register/gaps", response_model=list[DeviceGap])
async def register_gaps(
    since: datetime,
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> list[DeviceGap]:
    """Missing event numbers per gate phone."""
    return await register.gaps(db, access, since)


@router.get("/societies/{society_id}/register/export")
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


@router.get("/societies/{society_id}/register", response_model=Page[RegisterRow])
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


@router.get("/societies/{society_id}/register/{visit_id}", response_model=RegisterDetail)
async def get_register_entry(
    visit_id: UUID,
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> RegisterDetail:
    return await register.detail(db, access, visit_id)


@router.post(
    "/societies/{society_id}/register/{visit_id}/corrections",
    response_model=RegisterDetail,
    status_code=201,
)
async def add_correction(
    visit_id: UUID,
    body: CorrectionIn,
    access: Access = Depends(require("gate")),
    db: AsyncSession = Depends(get_db_session),
) -> RegisterDetail:
    return await register.correct(db, access, visit_id, body)
