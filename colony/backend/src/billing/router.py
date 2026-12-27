from datetime import date
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing import audience, books, charges, payments, runs, schedules
from src.billing.access import require_money, require_money_view
from src.billing.schemas import (
    BillableFlat,
    BillingSettingsIO,
    ChargeHeadIn,
    ChargeHeadOut,
    ChargeHeadPatch,
    DuesList,
    ExpenseIn,
    ExpenseList,
    FlatAmountIn,
    FlatDues,
    OpeningBalanceIn,
    PaymentIn,
    PaymentOut,
    ReasonIn,
    ReissueIn,
    RunBill,
    RunIn,
    RunOut,
    RunPreview,
    RunPublish,
    ScheduleIn,
    ScheduleOut,
    SchedulePatch,
    ScheduleStart,
)
from src.properties.access import Access, get_access
from src.shared.database import get_db_session
from src.shared.paging import Cursor, PageStart
from src.shared.schemas import Page

router = APIRouter(prefix="/api/societies/{society_id}/billing", tags=["billing"])


def _file(content: bytes, name: str) -> Response:
    return Response(
        content,
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": f'attachment; filename="{name}.csv"'},
    )


@router.get("/settings", response_model=BillingSettingsIO)
async def get_billing_settings(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> BillingSettingsIO:
    return await charges.get_settings(db, access.society.id)


@router.put("/settings", response_model=BillingSettingsIO)
async def save_billing_settings(
    body: BillingSettingsIO,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> BillingSettingsIO:
    return await charges.save_settings(db, access, body)


@router.get("/charges", response_model=list[ChargeHeadOut])
async def list_charges(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> list[ChargeHeadOut]:
    return await charges.list_heads(db, access.society.id)


@router.post("/charges", response_model=ChargeHeadOut, status_code=201)
async def create_charge(
    body: ChargeHeadIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> ChargeHeadOut:
    return await charges.create_head(db, access, body)


@router.patch("/charges/{charge_id}", response_model=ChargeHeadOut)
async def change_charge(
    charge_id: UUID,
    body: ChargeHeadPatch,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> ChargeHeadOut:
    """Bills already issued do not change."""
    return await charges.change_head(db, access, charge_id, body)


@router.put("/charges/{charge_id}/flats/{flat_id}", response_model=ChargeHeadOut)
async def set_flat_amount(
    charge_id: UUID,
    flat_id: UUID,
    body: FlatAmountIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> ChargeHeadOut:
    """The flat's own amount per month. Null takes it away."""
    return await charges.set_flat_amount(db, access, charge_id, flat_id, body.amount_paise)


@router.get("/flats", response_model=list[BillableFlat])
async def list_billable_flats(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> list[BillableFlat]:
    """Every flat in use, to choose from."""
    return await audience.billable_flats(db, access.society.id)


@router.get("/months", response_model=list[RunOut])
async def list_months(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> list[RunOut]:
    return await books.list_runs(db, access)


@router.post("/months/preview", response_model=RunPreview)
async def preview_month(
    body: RunIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> RunPreview:
    """Every bill as it would be. Saves nothing."""
    return await runs.preview(db, access, body)


@router.post("/months", response_model=list[RunOut], status_code=201)
async def publish_month(
    body: RunPublish,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> list[RunOut]:
    """Issues the bills and tells residents. A charge is billed once for a month."""
    await runs.publish(db, access, body)
    return await books.list_runs(db, access)


@router.get("/schedules", response_model=list[ScheduleOut])
async def list_schedules(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> list[ScheduleOut]:
    """The bills that go out by themselves every month."""
    return await schedules.list_schedules(db, access)


@router.post("/schedules/preview", response_model=RunPreview)
async def preview_schedule(
    body: ScheduleIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> RunPreview:
    return await schedules.preview(db, access, body)


@router.post("/schedules", response_model=list[ScheduleOut], status_code=201)
async def create_schedule(
    body: ScheduleStart,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> list[ScheduleOut]:
    """The first bills go out at once when their day has already come."""
    await schedules.create(db, access, body)
    return await schedules.list_schedules(db, access)


@router.patch("/schedules/{schedule_id}", response_model=list[ScheduleOut])
async def change_schedule(
    schedule_id: UUID,
    body: SchedulePatch,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> list[ScheduleOut]:
    """Include or leave out flats from the next bills on."""
    await schedules.change(db, access, schedule_id, body.who)
    return await schedules.list_schedules(db, access)


@router.post("/schedules/{schedule_id}/stop", status_code=204)
async def stop_schedule(
    schedule_id: UUID,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """No more bills from it. Bills already issued stay."""
    await schedules.stop(db, access, schedule_id)


@router.get("/months/{run_id}/bills", response_model=list[RunBill])
async def list_run_bills(
    run_id: UUID,
    access: Access = Depends(require_money_view),
    db: AsyncSession = Depends(get_db_session),
) -> list[RunBill]:
    return await books.run_bills(db, access, run_id)


@router.post("/months/{run_id}/bills", response_model=FlatDues, status_code=201)
async def issue_bill_again(
    run_id: UUID,
    body: ReissueIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> FlatDues:
    """After cancelling a wrong bill, or for a flat added late. Uses today's charges."""
    await runs.issue_again(db, access, run_id, body.flat_id)
    return await books.flat_dues(db, access, body.flat_id)


@router.post("/bills/{bill_id}/cancel", status_code=204)
async def cancel_bill(
    bill_id: UUID,
    body: ReasonIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await runs.cancel(db, access, bill_id, body.reason)


@router.get("/dues", response_model=DuesList)
async def list_dues(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> DuesList:
    return await books.list_dues(db, access)


@router.get("/dues/export")
async def export_dues(
    access: Access = Depends(require_money_view), db: AsyncSession = Depends(get_db_session)
) -> Response:
    return _file(await payments.export_dues(db, access), "dues")


@router.get("/flats/{flat_id}", response_model=FlatDues)
async def get_flat_dues(
    flat_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> FlatDues:
    """For the money team, and people of the flat who are allowed to see bills."""
    return await books.flat_dues(db, access, flat_id)


@router.post("/flats/{flat_id}/opening-balance", response_model=FlatDues, status_code=201)
async def set_opening_balance(
    flat_id: UUID,
    body: OpeningBalanceIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> FlatDues:
    """Old dues from the notebook."""
    await runs.opening_balance(db, access, flat_id, body)
    return await books.flat_dues(db, access, flat_id)


@router.get("/payments", response_model=Page[PaymentOut])
async def list_payments(
    before: Cursor | None = PageStart,
    limit: int = Query(default=50, ge=1, le=100),
    access: Access = Depends(require_money_view),
    db: AsyncSession = Depends(get_db_session),
) -> Page[PaymentOut]:
    return await payments.list_payments(db, access, before=before, limit=limit)


@router.post("/payments", response_model=PaymentOut, status_code=201)
async def record_payment(
    body: PaymentIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> PaymentOut:
    return await payments.record(db, access, body)


@router.get("/payments/export")
async def export_payments(
    start: date,
    end: date,
    access: Access = Depends(require_money_view),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    return _file(await payments.export_payments(db, access, start, end), f"payments-{start}-{end}")


@router.post("/payments/{payment_id}/reverse", response_model=PaymentOut)
async def reverse_payment(
    payment_id: UUID,
    body: ReasonIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> PaymentOut:
    """For a wrong entry. The receipt number stays used."""
    return await payments.reverse(db, access, payment_id, body.reason)


@router.get("/expenses", response_model=ExpenseList)
async def list_expenses(
    start: date,
    end: date,
    access: Access = Depends(require_money_view),
    db: AsyncSession = Depends(get_db_session),
) -> ExpenseList:
    return await payments.list_expenses(db, access, start, end)


@router.post("/expenses", status_code=204)
async def add_expense(
    body: ExpenseIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await payments.add_expense(db, access, body)


@router.post("/expenses/{expense_id}/cancel", status_code=204)
async def cancel_expense(
    expense_id: UUID,
    body: ReasonIn,
    access: Access = Depends(require_money),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await payments.cancel_expense(db, access, expense_id, body.reason)
