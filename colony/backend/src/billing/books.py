"""Reading bills and payments: what each flat owes."""

from collections import defaultdict
from collections.abc import Collection
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.access import can_view, require_flat_money
from src.billing.charges import get_settings
from src.billing.models import Bill, BillLine, BillRun, ChargeHead, Payment
from src.billing.money import Owed, Standing, settle
from src.billing.schemas import (
    BillOut,
    DuesList,
    DuesRow,
    FlatDues,
    LineOut,
    PaymentOut,
    RunBill,
    RunOut,
)
from src.gate.common import flat_labels, user_names
from src.properties.access import Access
from src.properties.common import society_today
from src.shared.errors import NotFound


async def standings(
    db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID] | None = None
) -> dict[UUID, Standing]:
    """Per flat that ever had a bill or a payment."""
    bills = select(Bill.flat_id, Bill.id, Bill.number, Bill.due_on, Bill.total_paise).where(
        Bill.society_id == society_id, Bill.cancelled_at.is_(None)
    )
    payments = (
        select(Payment.flat_id, func.sum(Payment.amount_paise))
        .where(Payment.society_id == society_id, Payment.reversed_at.is_(None))
        .group_by(Payment.flat_id)
    )
    if flat_ids is not None:
        bills = bills.where(Bill.flat_id.in_(flat_ids))
        payments = payments.where(Payment.flat_id.in_(flat_ids))
    owed: defaultdict[UUID, list[Owed]] = defaultdict(list)
    for flat_id, bill_id, number, due_on, total in await db.execute(bills):
        owed[flat_id].append(Owed(bill_id, number, due_on, total))
    paid = {flat_id: int(total) for flat_id, total in await db.execute(payments)}
    return {flat_id: settle(owed[flat_id], paid.get(flat_id, 0)) for flat_id in {*owed, *paid}}


async def list_dues(db: AsyncSession, access: Access) -> DuesList:
    society_id = access.society.id
    today = society_today(access.society)
    standing = await standings(db, society_id)
    billed = {
        flat_id: int(total)
        for flat_id, total in await db.execute(
            select(Bill.flat_id, func.sum(Bill.total_paise))
            .where(Bill.society_id == society_id, Bill.cancelled_at.is_(None))
            .group_by(Bill.flat_id)
        )
    }
    in_use = await flat_labels(db, society_id)
    # A flat taken out of use still shows while money is open.
    closed = {i for i, s in standing.items() if i not in in_use and (s.due_paise or s.credit_paise)}
    labels = in_use | await flat_labels(db, society_id, closed)
    rows = []
    for flat_id, label in labels.items():
        s = standing.get(flat_id) or settle([], 0)
        total = billed.get(flat_id, 0)
        late = s.oldest_unpaid is not None and s.oldest_unpaid < today
        rows.append(
            DuesRow(
                flat_id=flat_id,
                flat=label,
                billed_paise=total,
                paid_paise=total - s.due_paise + s.credit_paise,
                due_paise=s.due_paise,
                credit_paise=s.credit_paise,
                overdue_since=s.oldest_unpaid if late else None,
            )
        )
    return DuesList(
        due_paise=sum(r.due_paise for r in rows),
        overdue_flats=sum(r.overdue_since is not None for r in rows),
        rows=rows,
    )


async def flat_dues(db: AsyncSession, access: Access, flat_id: UUID) -> FlatDues:
    require_flat_money(access, flat_id)
    society_id = access.society.id
    label = (await flat_labels(db, society_id, [flat_id])).get(flat_id)
    if label is None:
        raise NotFound("flat_not_found", "Flat not found")
    office = can_view(access)
    standing = (await standings(db, society_id, [flat_id])).get(flat_id) or settle([], 0)
    query = (
        select(Bill, BillRun.month)
        .outerjoin(BillRun, BillRun.id == Bill.run_id)
        .where(Bill.society_id == society_id, Bill.flat_id == flat_id)
        .order_by(Bill.due_on.desc(), Bill.number.desc())
    )
    if not office:
        query = query.where(Bill.cancelled_at.is_(None))
    bills = (await db.execute(query)).all()
    lines: defaultdict[UUID, list[LineOut]] = defaultdict(list)
    for line in await db.scalars(
        select(BillLine)
        .where(BillLine.bill_id.in_([bill.id for bill, _ in bills]))
        .order_by(BillLine.kind, BillLine.label)
    ):
        lines[line.bill_id].append(LineOut.model_validate(line))
    today = society_today(access.society)
    outs = []
    for bill, month in bills:
        paid = standing.paid.get(bill.id, 0)
        live = bill.cancelled_at is None
        outs.append(
            BillOut.model_validate(
                {
                    "id": bill.id,
                    "number": bill.number,
                    "kind": bill.kind,
                    "month": month,
                    "issued_on": bill.issued_on,
                    "due_on": bill.due_on,
                    "billed_to": bill.billed_to_name if office else None,
                    "total_paise": bill.total_paise,
                    "paid_paise": paid,
                    "is_overdue": live and paid < bill.total_paise and bill.due_on < today,
                    "cancelled_at": bill.cancelled_at,
                    "cancel_reason": bill.cancel_reason,
                    "lines": lines[bill.id],
                }
            )
        )
    payments = await db.scalars(
        select(Payment)
        .where(Payment.society_id == society_id, Payment.flat_id == flat_id)
        .order_by(Payment.received_on.desc(), Payment.receipt_number.desc())
    )
    return FlatDues(
        flat_id=flat_id,
        flat=label,
        due_paise=standing.due_paise,
        credit_paise=standing.credit_paise,
        bills=outs,
        payments=await payment_outs(db, access, list(payments)),
        how_to_pay=(await get_settings(db, society_id)).how_to_pay,
    )


async def payment_outs(
    db: AsyncSession, access: Access, payments: Collection[Payment]
) -> list[PaymentOut]:
    labels = await flat_labels(db, access.society.id, {p.flat_id for p in payments})
    names = await user_names(db, {p.recorded_by_user_id for p in payments})
    office = can_view(access)
    return [
        PaymentOut.model_validate(
            {
                "id": p.id,
                "receipt_number": p.receipt_number,
                "flat_id": p.flat_id,
                "flat": labels[p.flat_id],
                "method": p.method,
                "amount_paise": p.amount_paise,
                "reference": p.reference,
                "received_on": p.received_on,
                "recorded_by": names.get(p.recorded_by_user_id) if office else None,
                "reversed_at": p.reversed_at,
                "reversal_reason": p.reversal_reason,
            }
        )
        for p in payments
    ]


async def list_runs(db: AsyncSession, access: Access) -> list[RunOut]:
    society_id = access.society.id
    runs = (
        await db.scalars(
            select(BillRun)
            .where(BillRun.society_id == society_id)
            .order_by(BillRun.month.desc(), BillRun.created_at.desc())
        )
    ).all()
    names = {
        head.id: head.name
        for head in await db.scalars(
            select(ChargeHead).where(ChargeHead.society_id == society_id).order_by(ChargeHead.name)
        )
    }
    settled: dict[UUID, int] = {}
    for standing in (await standings(db, society_id)).values():
        settled |= standing.paid
    totals: defaultdict[UUID, list[int]] = defaultdict(lambda: [0, 0, 0])
    for run_id, bill_id, total in await db.execute(
        select(Bill.run_id, Bill.id, Bill.total_paise).where(
            Bill.society_id == society_id, Bill.cancelled_at.is_(None), Bill.run_id.is_not(None)
        )
    ):
        if run_id is None:
            continue
        row = totals[run_id]
        row[0] += 1
        row[1] += total
        row[2] += settled.get(bill_id, 0)
    return [
        RunOut(
            id=r.id,
            charges=[name for i, name in names.items() if i in r.charge_head_ids],
            is_recurring=r.schedule_id is not None,
            month=r.month,
            due_on=r.due_on,
            bills=totals[r.id][0],
            total_paise=totals[r.id][1],
            paid_paise=totals[r.id][2],
        )
        for r in runs
    ]


async def run_bills(db: AsyncSession, access: Access, run_id: UUID) -> list[RunBill]:
    """The bills that count, in flat order."""
    society_id = access.society.id
    if (
        await db.scalar(
            select(BillRun.id).where(BillRun.society_id == society_id, BillRun.id == run_id)
        )
        is None
    ):
        raise NotFound("bill_run_not_found", "Bills not found")
    bills = {
        bill.flat_id: bill
        for bill in await db.scalars(
            select(Bill).where(
                Bill.society_id == society_id, Bill.run_id == run_id, Bill.cancelled_at.is_(None)
            )
        )
    }
    standing = await standings(db, society_id, bills)
    return [
        RunBill(
            id=bills[flat_id].id,
            flat_id=flat_id,
            flat=label,
            number=bills[flat_id].number,
            total_paise=bills[flat_id].total_paise,
            paid_paise=standing[flat_id].paid[bills[flat_id].id],
        )
        for flat_id, label in (await flat_labels(db, society_id, bills)).items()
    ]
