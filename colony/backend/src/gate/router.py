from datetime import date, datetime
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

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
from src.properties.access import Access, get_access, require_admin, require_office
from src.shared.database import get_db_session
from src.shared.schemas import Page

router = APIRouter(prefix="/api", tags=["gate"])


@router.post("/gate/enrol", response_model=EnrolOut)
async def enrol_gate_phone(
    body: EnrolIn,
    db: AsyncSession = Depends(get_db_session),
) -> EnrolOut:
    """Exchange the one-time code for this phone's token."""
    raise NotImplementedError


@router.get("/gate/data", response_model=GateData)
async def get_gate_data(
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> GateData:
    """Also updates last_seen_at."""
    raise NotImplementedError


@router.post("/gate/shifts", response_model=ShiftOut, status_code=201)
async def start_shift(
    body: ShiftIn,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> ShiftOut:
    """Ends any open shift on this phone first. 401 wrong_pin; 429 pin_locked after 5 wrong PINs."""
    raise NotImplementedError


@router.post("/gate/shifts/{shift_id}/end", response_model=ShiftOut)
async def end_shift(
    shift_id: UUID,
    body: ShiftEnd,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> ShiftOut:
    raise NotImplementedError


@router.post("/gate/sync", response_model=SyncOut)
async def sync_events(
    body: SyncIn,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> SyncOut:
    """Saves events in order. Each has its own result, so one bad event never blocks the rest."""
    raise NotImplementedError


@router.get("/gate/visits", response_model=list[VisitOut])
async def list_gate_visits(
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> list[VisitOut]:
    """Waiting, approved and inside visits, plus any that finished in the last hour."""
    raise NotImplementedError


@router.post("/gate/visits/{visit_id}/photo", response_model=VisitOut)
async def add_visit_photo(
    visit_id: UUID,
    file: UploadFile,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """One photo per visit; sending it again changes nothing."""
    raise NotImplementedError


@router.post("/gate/call-number", response_model=CallNumber)
async def get_call_number(
    body: CallNumberIn,
    phone: GatePhone = Depends(get_gate_phone),
    db: AsyncSession = Depends(get_db_session),
) -> CallNumber:
    """The number of a flat's first approver. Every look-up is audited."""
    raise NotImplementedError


@router.get("/societies/{society_id}/gates", response_model=list[GateOut])
async def list_gates(
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> list[GateOut]:
    raise NotImplementedError


@router.post("/societies/{society_id}/gates", response_model=GateOut, status_code=201)
async def create_gate(
    body: GateIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> GateOut:
    raise NotImplementedError


@router.get("/societies/{society_id}/gate-devices", response_model=list[GateDeviceOut])
async def list_gate_devices(
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> list[GateDeviceOut]:
    raise NotImplementedError


@router.post(
    "/societies/{society_id}/gate-devices", response_model=GateDeviceCreated, status_code=201
)
async def create_gate_device(
    body: GateDeviceIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> GateDeviceCreated:
    raise NotImplementedError


@router.post(
    "/societies/{society_id}/gate-devices/{device_id}/revoke", response_model=GateDeviceOut
)
async def revoke_gate_device(
    device_id: UUID,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> GateDeviceOut:
    raise NotImplementedError


@router.get("/societies/{society_id}/visits", response_model=Page[VisitOut])
async def list_my_visits(
    before: datetime | None = None,
    limit: int = Query(default=30, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> Page[VisitOut]:
    """Visits to flats I am active in, only since I joined the flat."""
    raise NotImplementedError


@router.get("/societies/{society_id}/visits/{visit_id}", response_model=VisitOut)
async def get_my_visit(
    visit_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    raise NotImplementedError


@router.post("/societies/{society_id}/visits/{visit_id}/decision", response_model=VisitOut)
async def decide_visit(
    visit_id: UUID,
    body: DecisionIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """The first answer counts. 409 already_answered (details.decided_by, details.decision)."""
    raise NotImplementedError


@router.post("/societies/{society_id}/visits/{visit_id}/check", response_model=VisitOut)
async def check_visit(
    visit_id: UUID,
    body: CheckIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """After a phone approval: was this your visitor? A dispute notifies the office."""
    raise NotImplementedError


@router.get("/societies/{society_id}/passes", response_model=list[PassOut])
async def list_passes(
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> list[PassOut]:
    """Passes of my flats from the last 30 days."""
    raise NotImplementedError


@router.post("/societies/{society_id}/passes", response_model=PassOut, status_code=201)
async def create_pass(
    body: PassIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PassOut:
    """Someone who approves visitors for the flat."""
    raise NotImplementedError


@router.post("/societies/{society_id}/passes/{pass_id}/cancel", response_model=PassOut)
async def cancel_pass(
    pass_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PassOut:
    raise NotImplementedError


@router.get("/societies/{society_id}/daily-help", response_model=list[DailyHelpOut])
async def list_daily_help(
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> list[DailyHelpOut]:
    """Office: all. Residents: those who work in their flats."""
    raise NotImplementedError


@router.post("/societies/{society_id}/daily-help", response_model=DailyHelpOut, status_code=201)
async def create_daily_help(
    body: DailyHelpIn,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> DailyHelpOut:
    raise NotImplementedError


@router.patch("/societies/{society_id}/daily-help/{daily_help_id}", response_model=DailyHelpOut)
async def update_daily_help(
    daily_help_id: UUID,
    body: DailyHelpPatch,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> DailyHelpOut:
    raise NotImplementedError


@router.get("/societies/{society_id}/register/today", response_model=GateToday)
async def register_today(
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> GateToday:
    raise NotImplementedError


@router.get("/societies/{society_id}/register/gaps", response_model=list[DeviceGap])
async def register_gaps(
    since: datetime,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> list[DeviceGap]:
    """Missing event numbers per gate phone."""
    raise NotImplementedError


@router.get("/societies/{society_id}/register/export")
async def export_register(
    start: date,
    end: date,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    """CSV, at most 92 days, society's local dates. Audited."""
    raise NotImplementedError


@router.get("/societies/{society_id}/register", response_model=Page[RegisterRow])
async def list_register(
    start: datetime | None = None,
    before: datetime | None = None,
    flat_id: UUID | None = None,
    kind: VisitKind | None = None,
    flagged: bool = False,
    q: str | None = Query(default=None, max_length=60),
    limit: int = Query(default=50, ge=1, le=100),
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> Page[RegisterRow]:
    """``q`` matches visitor name, vehicle number or company."""
    raise NotImplementedError


@router.get("/societies/{society_id}/register/{visit_id}", response_model=RegisterDetail)
async def get_register_entry(
    visit_id: UUID,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> RegisterDetail:
    raise NotImplementedError


@router.post(
    "/societies/{society_id}/register/{visit_id}/corrections",
    response_model=RegisterDetail,
    status_code=201,
)
async def add_correction(
    visit_id: UUID,
    body: CorrectionIn,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> RegisterDetail:
    raise NotImplementedError
