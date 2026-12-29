from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate import (
    daily_help,
    desk,
    entries,
    gates,
    passes,
    retention,  # noqa: F401  (registers the periodic job)
    shifts,
    visits,
)
from src.gate.models import GuardShift
from src.gate.register_router import router as register_router
from src.gate.schemas import (
    CallNumber,
    CallNumberIn,
    CheckIn,
    CodeIn,
    DailyHelpIn,
    DailyHelpOut,
    DailyHelpPatch,
    DecisionIn,
    GateCodeOut,
    GateDesk,
    GateIn,
    GateOut,
    KnownVisitorOut,
    NewVisit,
    PassIn,
    PassOut,
    PhoneAnswerIn,
    ShiftIn,
    ShiftOut,
    VisitOut,
)
from src.gate.shifts import require_open_shift
from src.properties.access import Access, get_access, require
from src.shared.database import get_db_session
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page, PhoneInput

router = APIRouter(prefix="/api/societies/{society_id}", tags=["gate"])


# ---- Gates & entry desk ----
@router.get("/gates", response_model=list[GateOut])
async def list_gates(
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> list[GateOut]:
    return await gates.list_gates(db, access)


@router.post("/gates", response_model=GateOut, status_code=201)
async def create_gate(
    body: GateIn,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> GateOut:
    return await gates.create_gate(db, access, body)


@router.get("/gate/desk", response_model=GateDesk)
async def get_desk(
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> GateDesk:
    return await desk.desk(db, access)


@router.post("/gate/shifts", response_model=ShiftOut, status_code=201)
async def start_shift(
    body: ShiftIn,
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> ShiftOut:
    """Ends my other open shift in this society first."""
    return await shifts.start(db, access, body)


@router.post("/gate/shifts/{shift_id}/end", response_model=ShiftOut)
async def end_shift(
    shift_id: UUID,
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> ShiftOut:
    return await shifts.end(db, access, shift_id)


@router.get("/gate/shifts/{shift_id}/visits", response_model=list[VisitOut])
async def list_shift_visits(
    shift_id: UUID,
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> list[VisitOut]:
    """Visits my open shift recorded something for, newest first."""
    return await visits.list_for_shift(db, access, shift_id)


@router.get("/gate/visits", response_model=list[VisitOut])
async def list_gate_visits(
    access: Access = Depends(require("gate_entry")),
    db: AsyncSession = Depends(get_db_session),
) -> list[VisitOut]:
    """Waiting, expired (1h), approved (24h), inside, and finished in the last hour."""
    return await visits.list_for_gate(db, access)


@router.post("/gate/visits", response_model=VisitOut, status_code=201)
async def arrive_visit(
    body: NewVisit,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await entries.arrive(db, access, shift, body)


@router.post("/gate/visits/{visit_id}/ask-again", response_model=VisitOut)
async def ask_again(
    visit_id: UUID,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await entries.ask_again(db, access, shift, visit_id)


@router.post("/gate/visits/{visit_id}/enter", response_model=VisitOut)
async def enter_visit(
    visit_id: UUID,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await entries.enter(db, access, shift, visit_id)


@router.post("/gate/visits/{visit_id}/leave", response_model=VisitOut)
async def leave_visit(
    visit_id: UUID,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await entries.leave(db, access, shift, visit_id)


@router.post("/gate/visits/{visit_id}/turn-away", response_model=VisitOut)
async def turn_away_visit(
    visit_id: UUID,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await entries.turn_away(db, access, shift, visit_id)


@router.post("/gate/visits/{visit_id}/phone-answer", response_model=VisitOut)
async def phone_answer_visit(
    visit_id: UUID,
    body: PhoneAnswerIn,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await entries.phone_answer(db, access, shift, visit_id, body)


@router.post("/gate/visits/{visit_id}/call-number", response_model=CallNumber)
async def get_call_number(
    visit_id: UUID,
    body: CallNumberIn,
    access: Access = Depends(require("gate_entry")),
    shift: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> CallNumber:
    """The number of a flat's first approver. Every look-up is audited."""
    return await desk.call_number(db, access, shift, visit_id, body)


@router.post("/gate/codes", response_model=GateCodeOut)
async def lookup_code(
    body: CodeIn,
    access: Access = Depends(require("gate_entry")),
    _: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> GateCodeOut:
    return await desk.lookup_code(db, access, body)


@router.get("/gate/known-visitor", response_model=KnownVisitorOut)
async def get_known_visitor(
    phone: PhoneInput,
    access: Access = Depends(require("gate_entry")),
    _: GuardShift = Depends(require_open_shift),
    db: AsyncSession = Depends(get_db_session),
) -> KnownVisitorOut:
    return await desk.known_visitor(db, access, phone)


# ---- Residents ----
@router.get("/visits", response_model=Page[VisitOut])
async def list_my_visits(
    before: Cursor | None = PageStart,
    limit: int = Query(default=30, ge=1, le=100),
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> Page[VisitOut]:
    """Visits to flats I am active in, only since I joined the flat."""
    return await visits.list_mine(db, access, before, limit)


@router.get("/visits/{visit_id}", response_model=VisitOut)
async def get_my_visit(
    visit_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    return await visits.get_mine(db, access, visit_id)


@router.post("/visits/{visit_id}/decision", response_model=VisitOut)
async def decide_visit(
    visit_id: UUID,
    body: DecisionIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """The first answer counts. 409 already_answered (details.decided_by, details.decision)."""
    return await visits.decide(db, access, visit_id, body)


@router.post("/visits/{visit_id}/check", response_model=VisitOut)
async def check_visit(
    visit_id: UUID,
    body: CheckIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VisitOut:
    """After a phone approval: was this your visitor? A dispute notifies the office."""
    return await visits.check(db, access, visit_id, body)


@router.get("/passes", response_model=list[PassOut])
async def list_passes(
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> list[PassOut]:
    """Passes of my flats from the last 30 days."""
    return await passes.list_mine(db, access)


@router.post("/passes", response_model=PassOut, status_code=201)
async def create_pass(
    body: PassIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PassOut:
    """Someone who approves visitors for the flat."""
    return await passes.create(db, access, body)


@router.post("/passes/{pass_id}/cancel", response_model=PassOut)
async def cancel_pass(
    pass_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PassOut:
    return await passes.cancel(db, access, pass_id)


@router.get("/daily-help", response_model=list[DailyHelpOut])
async def list_daily_help(
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> list[DailyHelpOut]:
    """Office: all. Residents: those who work in their flats."""
    return await daily_help.list_for(db, access)


@router.post("/daily-help", response_model=DailyHelpOut, status_code=201)
async def create_daily_help(
    body: DailyHelpIn,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> DailyHelpOut:
    return await daily_help.create(db, access, body)


@router.patch("/daily-help/{daily_help_id}", response_model=DailyHelpOut)
async def update_daily_help(
    daily_help_id: UUID,
    body: DailyHelpPatch,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> DailyHelpOut:
    return await daily_help.update_one(db, access, daily_help_id, body)


router.include_router(register_router)
