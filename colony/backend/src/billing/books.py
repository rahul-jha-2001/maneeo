"""What each flat owes, and which payment paid which bill."""

from collections import defaultdict, deque
from collections.abc import Collection
from datetime import date
from typing import Any
from uuid import UUID

from sqlalchemy import Select, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.access import require_flat_money
from src.billing.charges import get_settings
from src.billing.models import Bill, BillLine, BillRun, ChargeHead, Payment, PaymentBill
from src.billing.money import Standing
from src.billing.schemas import (
    BillOut,
    CoveredBill,
    CoveringPayment,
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
from src.properties.models import FlatUser
from src.shared.errors import NotFound


def _bills(society_id: UUID, flat_ids: Collection[UUID] | None) -> Select[*tuple[Any, ...]]:
    """Live bills, each with how much of it is paid."""
    query = (
        select(
            Bill.flat_id,
            Bill.id,
            Bill.due_on,
            Bill.total_paise,
            func.coalesce(func.sum(PaymentBill.amount_paise), 0).label("paid"),
        )
        .outerjoin(PaymentBill, PaymentBill.bill_id == Bill.id)
        .where(Bill.society_id == society_id, Bill.cancelled_at.is_(None))
        .group_by(Bill.id)
    )
    return query if flat_ids is None else query.where(Bill.flat_id.in_(flat_ids))


def _payments(society_id: UUID, flat_ids: Collection[UUID] | None) -> Select[*tuple[Any, ...]]:
    """Live payments, each with how much of it has gone to bills."""
    query = (
        select(
            Payment.flat_id,
            Payment.id,
            Payment.amount_paise,
            func.coalesce(func.sum(PaymentBill.amount_paise), 0).label("used"),
        )
        .outerjoin(PaymentBill, PaymentBill.payment_id == Payment.id)
        .where(Payment.society_id == society_id, Payment.reversed_at.is_(None))
        .group_by(Payment.id)
    )
    return query if flat_ids is None else query.where(Payment.flat_id.in_(flat_ids))


async def cover(db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID]) -> None:
    """Gives money not yet used to bills not fully paid: oldest received to oldest due.
    Call under ``lock_books`` after any change to a flat's bills or payments."""
    await db.flush()
    owing: defaultdict[UUID, deque[tuple[UUID, int]]] = defaultdict(deque)
    bills = _bills(society_id, flat_ids).order_by(Bill.due_on, Bill.number)
    for bill in await db.execute(bills):
        if bill.paid < bill.total_paise:
            owing[bill.flat_id].append((bill.id, bill.total_paise - int(bill.paid)))
    rows = []
    payments = _payments(society_id, flat_ids).order_by(Payment.received_on, Payment.receipt_number)
    for payment in await db.execute(payments):
        left = payment.amount_paise - int(payment.used)
        queue = owing[payment.flat_id]
        while left and queue:
            bill_id, open_paise = queue.popleft()
            part = min(left, open_paise)
            left -= part
            if part < open_paise:
                queue.appendleft((bill_id, open_paise - part))
            rows.append(
                {
                    "society_id": society_id,
                    "payment_id": payment.id,
                    "bill_id": bill_id,
                    "amount_paise": part,
                }
            )
    if not rows:
        return
    insert_rows = insert(PaymentBill).values(rows)
    # A payment with money over can return to a bill it already paid part of, when another
    # payment on that bill is reversed.
    await db.execute(
        insert_rows.on_conflict_do_update(
            index_elements=[PaymentBill.payment_id, PaymentBill.bill_id],
            set_={"amount_paise": PaymentBill.amount_paise + insert_rows.excluded.amount_paise},
        )
    )


async def standings(
    db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID] | None = None
) -> dict[UUID, Standing]:
    """Per flat that ever had a bill or a payment."""
    flats: defaultdict[UUID, Standing] = defaultdict(Standing)
    for bill in await db.execute(_bills(society_id, flat_ids)):
        standing = flats[bill.flat_id]
        standing.paid[bill.id] = int(bill.paid)
        if bill.paid < bill.total_paise:
            standing.due_paise += bill.total_paise - int(bill.paid)
            standing.oldest_unpaid = min(standing.oldest_unpaid or bill.due_on, bill.due_on)
    for payment in await db.execute(_payments(society_id, flat_ids)):
        flats[payment.flat_id].credit_paise += payment.amount_paise - int(payment.used)
    return dict(flats)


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
        s = standing.get(flat_id) or Standing()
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


async def _household_start(db: AsyncSession, access: Access, flat_id: UUID) -> date:
    """When the reader's household came: the head's date for family, else their own."""
    home = access.home_in(flat_id)
    assert home is not None  # require_flat_money let them in without the money permission
    if home.household_of_id is None:
        return home.starts_on
    return (await db.get_one(FlatUser, home.household_of_id)).starts_on


async def flat_dues(db: AsyncSession, access: Access, flat_id: UUID) -> FlatDues:
    require_flat_money(access, flat_id)
    society_id = access.society.id
    label = (await flat_labels(db, society_id, [flat_id])).get(flat_id)
    if label is None:
        raise NotFound("flat_not_found", "Flat not found")
    office = access.can("money")
    standing = (await standings(db, society_id, [flat_id])).get(flat_id) or Standing()
    since = None if office else await _household_start(db, access, flat_id)
    query = (
        select(Bill, BillRun.month)
        .outerjoin(BillRun, BillRun.id == Bill.run_id)
        .where(Bill.society_id == society_id, Bill.flat_id == flat_id)
        .order_by(Bill.due_on.desc(), Bill.number.desc())
    )
    if not office:
        query = query.where(Bill.cancelled_at.is_(None))
    bills = (await db.execute(query)).all()
    money = select(Payment).where(Payment.society_id == society_id, Payment.flat_id == flat_id)
    if since is not None:
        # Dues belong to the flat; what an earlier household paid does not.
        money = money.where(Payment.received_on >= since)
        bills = [
            row
            for row in bills
            if standing.paid.get(row.Bill.id, 0) < row.Bill.total_paise
            or row.Bill.issued_on >= since
        ]
    payments = (
        await db.scalars(money.order_by(Payment.received_on.desc(), Payment.receipt_number.desc()))
    ).all()
    covered: defaultdict[UUID, list[CoveringPayment]] = defaultdict(list)
    seen = {p.id: p for p in payments}
    for row in await db.scalars(select(PaymentBill).where(PaymentBill.payment_id.in_(seen))):
        payment = seen[row.payment_id]
        covered[row.bill_id].append(
            CoveringPayment(
                payment_id=payment.id,
                receipt_number=payment.receipt_number,
                amount_paise=row.amount_paise,
                received_on=payment.received_on,
            )
        )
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
                    "payments": sorted(
                        covered[bill.id], key=lambda p: (p.received_on, p.receipt_number)
                    ),
                }
            )
        )
    return FlatDues(
        flat_id=flat_id,
        flat=label,
        due_paise=standing.due_paise,
        credit_paise=standing.credit_paise,
        bills=outs,
        payments=await payment_outs(db, access, payments),
        how_to_pay=(await get_settings(db, society_id)).how_to_pay,
    )


async def payment_outs(
    db: AsyncSession, access: Access, payments: Collection[Payment]
) -> list[PaymentOut]:
    labels = await flat_labels(db, access.society.id, {p.flat_id for p in payments})
    names = await user_names(db, {p.recorded_by_user_id for p in payments})
    office = access.can("money")
    covered: defaultdict[UUID, list[CoveredBill]] = defaultdict(list)
    rows = await db.execute(
        select(PaymentBill.payment_id, Bill.id, Bill.number, PaymentBill.amount_paise)
        .join(Bill, Bill.id == PaymentBill.bill_id)
        .where(PaymentBill.payment_id.in_([p.id for p in payments]))
        .order_by(Bill.due_on, Bill.number)
    )
    for payment_id, bill_id, number, amount in rows:
        covered[payment_id].append(CoveredBill(bill_id=bill_id, number=number, amount_paise=amount))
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
                "bills": covered[p.id],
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
