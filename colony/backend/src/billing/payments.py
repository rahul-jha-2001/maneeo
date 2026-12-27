"""Money the office received, expenses, and the spreadsheets for the accountant."""

import csv
import io
from collections.abc import Iterable
from datetime import date
from uuid import UUID

from sqlalchemy import delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.access import lock_books, next_numbers
from src.billing.books import cover, list_dues, payment_outs
from src.billing.messages import tell_payment
from src.billing.models import Expense, Payment, PaymentBill
from src.billing.schemas import ExpenseIn, ExpenseList, ExpenseOut, PaymentIn, PaymentOut
from src.files import service as files
from src.gate.common import require_flats, user_names
from src.gate.export import safe_cell
from src.properties.access import Access
from src.properties.common import audit, society_today
from src.shared.errors import Conflict, NotFound, Unprocessable
from src.shared.models import utc_now
from src.shared.paging import Cursor
from src.shared.schemas import Page, PhotoLink

_MAX_DAYS = 400


async def _saved_before(db: AsyncSession, access: Access, body: PaymentIn) -> Payment | None:
    saved = await db.get(Payment, body.id)
    if saved is not None and (
        saved.society_id != access.society.id
        or (saved.flat_id, saved.amount_paise) != (body.flat_id, body.amount_paise)
    ):
        raise Conflict("id_taken", "This payment was already saved with other details")
    return saved


async def record(db: AsyncSession, access: Access, body: PaymentIn) -> PaymentOut:
    society_id = access.society.id
    payment = await _saved_before(db, access, body)
    if payment is None:
        if body.received_on > society_today(access.society):
            raise Unprocessable("future_date", "The date has not come yet")
        if body.method != "cash" and body.reference is None:
            raise Unprocessable("reference_required", "Write the UTR or cheque number")
        await require_flats(db, society_id, [body.flat_id])
        await lock_books(db, society_id)
        # Someone may have saved the same form while this one waited for the lock.
        payment = await _saved_before(db, access, body)
    if payment is None:
        payment = Payment(
            society_id=society_id,
            receipt_number=await next_numbers(db, society_id, "receipt"),
            recorded_by_user_id=access.user.id,
            **body.model_dump(),
        )
        db.add(payment)
        await cover(db, society_id, [payment.flat_id])
        audit(
            db,
            access,
            "payment.recorded",
            "payment",
            payment.id,
            receipt=payment.receipt_number,
            amount_paise=payment.amount_paise,
        )
        await tell_payment(db, payment)
        await db.commit()
    return (await payment_outs(db, access, [payment]))[0]


async def reverse(db: AsyncSession, access: Access, payment_id: UUID, reason: str) -> PaymentOut:
    await lock_books(db, access.society.id)
    payment = await db.scalar(
        select(Payment).where(Payment.society_id == access.society.id, Payment.id == payment_id)
    )
    if payment is None:
        raise NotFound("payment_not_found", "Payment not found")
    if payment.reversed_at is not None:
        raise Conflict("already_reversed", "This payment is already cancelled")
    payment.reversed_at, payment.reversal_reason = utc_now(), reason
    payment.reversed_by_user_id = access.user.id
    audit(
        db,
        access,
        "payment.reversed",
        "payment",
        payment.id,
        receipt=payment.receipt_number,
        reason=reason,
    )
    await db.execute(delete(PaymentBill).where(PaymentBill.payment_id == payment.id))
    await cover(db, access.society.id, [payment.flat_id])
    await tell_payment(db, payment, reversed_=True)
    await db.commit()
    return (await payment_outs(db, access, [payment]))[0]


async def list_payments(
    db: AsyncSession, access: Access, *, before: Cursor | None, limit: int
) -> Page[PaymentOut]:
    query = select(Payment).where(Payment.society_id == access.society.id)
    if before is not None:
        query = query.where(before.older(Payment.created_at, Payment.id))
    query = query.order_by(Payment.created_at.desc(), Payment.id.desc())
    rows = (await db.scalars(query.limit(limit + 1))).all()
    page = rows[:limit]
    return Page(
        items=await payment_outs(db, access, page),
        next_before=str(Cursor(page[-1].created_at, page[-1].id)) if len(rows) > limit else None,
    )


def _check_range(start: date, end: date) -> None:
    if not 0 <= (end - start).days <= _MAX_DAYS:
        raise Unprocessable("invalid_range", "Choose at most 400 days")


async def add_expense(db: AsyncSession, access: Access, body: ExpenseIn) -> None:
    society_id = access.society.id
    if (saved := await db.get(Expense, body.id)) is not None:
        if saved.society_id != society_id or saved.amount_paise != body.amount_paise:
            raise Conflict("id_taken", "This expense was already saved with other details")
        return
    if body.spent_on > society_today(access.society):
        raise Unprocessable("future_date", "The date has not come yet")
    if body.photo_id is not None:
        await files.require_files(
            db,
            society_id=society_id,
            file_ids=[body.photo_id],
            purpose="expense",
            user_id=access.user.id,
        )
    db.add(
        Expense(
            society_id=society_id,
            recorded_by_user_id=access.user.id,
            file_id=body.photo_id,
            **body.model_dump(exclude={"photo_id"}),
        )
    )
    try:
        await db.flush()
    except IntegrityError as error:
        raise Conflict("id_taken", "This expense was already saved") from error
    audit(db, access, "expense.added", "expense", body.id, amount_paise=body.amount_paise)
    await db.commit()


async def cancel_expense(db: AsyncSession, access: Access, expense_id: UUID, reason: str) -> None:
    expense = await db.scalar(
        select(Expense)
        .where(Expense.society_id == access.society.id, Expense.id == expense_id)
        .with_for_update()
    )
    if expense is None:
        raise NotFound("expense_not_found", "Expense not found")
    if expense.cancelled_at is not None:
        raise Conflict("already_cancelled", "This expense is already cancelled")
    expense.cancelled_at, expense.cancel_reason = utc_now(), reason
    audit(db, access, "expense.cancelled", "expense", expense.id, reason=reason)
    await db.commit()


async def list_expenses(db: AsyncSession, access: Access, start: date, end: date) -> ExpenseList:
    _check_range(start, end)
    within = (
        Expense.society_id == access.society.id,
        Expense.spent_on >= start,
        Expense.spent_on <= end,
    )
    rows = (
        await db.scalars(
            select(Expense)
            .where(*within)
            .order_by(Expense.spent_on.desc(), Expense.created_at.desc())
            .limit(2000)
        )
    ).all()
    total = await db.scalar(
        select(func.sum(Expense.amount_paise)).where(*within, Expense.cancelled_at.is_(None))
    )
    names = await user_names(db, {e.recorded_by_user_id for e in rows})
    links = await files.file_links(
        db, society_id=access.society.id, file_ids={e.file_id for e in rows if e.file_id}
    )
    items = []
    for e in rows:
        link = links.get(e.file_id) if e.file_id else None
        items.append(
            ExpenseOut(
                id=e.id,
                spent_on=e.spent_on,
                category=e.category,
                payee=e.payee,
                amount_paise=e.amount_paise,
                note=e.note,
                photo=PhotoLink(id=e.file_id, url=link) if e.file_id and link else None,
                recorded_by=names.get(e.recorded_by_user_id, ""),
                cancelled_at=e.cancelled_at,
                cancel_reason=e.cancel_reason,
            )
        )
    return ExpenseList(total_paise=int(total or 0), items=items)


def _csv(headings: list[str], rows: Iterable[list[str]]) -> bytes:
    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(headings)
    for row in rows:
        writer.writerow([safe_cell(cell) for cell in row])
    return out.getvalue().encode("utf-8-sig")  # the mark makes Excel read Hindi correctly


def _amount(paise: int) -> str:
    return f"{paise // 100}.{paise % 100:02d}"


async def export_dues(db: AsyncSession, access: Access) -> bytes:
    rows = (await list_dues(db, access)).rows
    audit(db, access, "dues.exported", "society", access.society.id)
    await db.commit()
    return _csv(
        ["Flat", "Billed", "Paid", "Due", "Credit", "Overdue since"],
        (
            [
                r.flat,
                _amount(r.billed_paise),
                _amount(r.paid_paise),
                _amount(r.due_paise),
                _amount(r.credit_paise),
                str(r.overdue_since or ""),
            ]
            for r in rows
        ),
    )


async def export_payments(db: AsyncSession, access: Access, start: date, end: date) -> bytes:
    _check_range(start, end)
    rows = (
        await db.scalars(
            select(Payment)
            .where(
                Payment.society_id == access.society.id,
                Payment.received_on >= start,
                Payment.received_on <= end,
            )
            .order_by(Payment.received_on, Payment.receipt_number)
        )
    ).all()
    outs = await payment_outs(db, access, rows)
    audit(db, access, "payments.exported", "society", access.society.id)
    await db.commit()
    return _csv(
        ["Receipt", "Date", "Flat", "Method", "Reference", "Amount", "Recorded by", "Cancelled"],
        (
            [
                str(p.receipt_number),
                str(p.received_on),
                p.flat,
                p.method,
                p.reference or "",
                _amount(p.amount_paise),
                p.recorded_by or "",
                p.reversal_reason or "",
            ]
            for p in outs
        ),
    )
