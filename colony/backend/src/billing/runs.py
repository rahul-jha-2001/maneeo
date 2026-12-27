"""Making bills: preview and publish, single bills, opening balances, cancelling."""

from collections import defaultdict
from collections.abc import Collection
from dataclasses import dataclass
from datetime import date
from uuid import UUID, uuid4

from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.access import lock_books, next_numbers
from src.billing.audience import check_audience, flats_in
from src.billing.books import cover, standings
from src.billing.charges import get_settings
from src.billing.messages import tell_new_bills
from src.billing.models import (
    Bill,
    BillLine,
    BillRun,
    ChargeHead,
    FlatCharge,
    PaymentBill,
)
from src.billing.schemas import (
    Audience,
    LineOut,
    OpeningBalanceIn,
    PreviewBill,
    PreviewProblem,
    RunIn,
    RunPreview,
    RunPublish,
)
from src.gate.common import flat_labels, require_flats
from src.identity.models import User
from src.properties.access import Access
from src.properties.common import audit, flush_unique, society_today
from src.properties.models import Flat, FlatUser, Society
from src.shared.errors import Conflict, NotFound, Unprocessable
from src.shared.models import utc_now


@dataclass
class Draft:
    flat_id: UUID
    label: str
    billed_to: str
    lines: list[BillLine]

    @property
    def total(self) -> int:
        return sum(line.amount_paise for line in self.lines)


def _line(kind: str, label: str, rate: int, quantity: int = 1, **links: UUID) -> BillLine:
    return BillLine(
        id=uuid4(),
        kind=kind,
        label=label,
        quantity=quantity,
        rate_paise=rate,
        amount_paise=quantity * rate,
        **links,
    )


async def draft(
    db: AsyncSession,
    society: Society,
    charge_ids: Collection[UUID],
    flat_ids: Collection[UUID] | None = None,
) -> tuple[list[Draft], list[PreviewProblem]]:
    society_id = society.id
    labels = await flat_labels(db, society_id)
    if flat_ids is not None:
        labels = {i: label for i, label in labels.items() if i in flat_ids}
    area_rows = await db.execute(select(Flat.id, Flat.area_sqft).where(Flat.id.in_(labels)))
    areas = {row.id: row.area_sqft for row in area_rows}
    heads = (
        await db.scalars(
            select(ChargeHead)
            .where(
                ChargeHead.society_id == society_id,
                ChargeHead.id.in_(charge_ids),
                ChargeHead.is_active.is_(True),
            )
            .order_by(ChargeHead.name)
        )
    ).all()
    own = {
        (c.flat_id, c.charge_head_id): c.amount_paise
        for c in await db.scalars(select(FlatCharge).where(FlatCharge.society_id == society_id))
    }
    names = await _billed_to(db, society_id)
    late = await _late_lines(db, society, labels)
    for_everyone = any(head.basis != "chosen_flats" for head in heads)
    drafts, problems = [], []
    for flat_id, label in labels.items():
        lines = []
        for head in heads:
            amount = own.get((flat_id, head.id))
            quantity, rate = 1, head.rate_paise
            if amount is not None:
                rate = amount
            elif head.basis == "chosen_flats":
                continue
            elif head.basis == "per_sqft":
                area = areas[flat_id]
                if area is None:
                    problems.append(
                        PreviewProblem(
                            flat_id=flat_id, flat=label, code="no_area", charge=head.name
                        )
                    )
                    continue
                quantity = area
            if rate:
                lines.append(_line("charge", head.name, rate, quantity, charge_head_id=head.id))
        if lines:
            # A late fee waits for the flat's next bill. It never makes a bill of its own.
            lines += late[flat_id]
            drafts.append(Draft(flat_id, label, names.get(flat_id, label), lines))
        elif for_everyone and not any(p.flat_id == flat_id for p in problems):
            problems.append(
                PreviewProblem(flat_id=flat_id, flat=label, code="no_charges", charge=None)
            )
    return drafts, problems


async def _billed_to(db: AsyncSession, society_id: UUID) -> dict[UUID, str]:
    """Whoever pays for the flat: the owner before the tenant, and the one there longest."""
    rows = await db.execute(
        select(FlatUser.flat_id, User.display_name)
        .join(User, User.id == FlatUser.user_id)
        .where(
            FlatUser.society_id == society_id,
            FlatUser.status == "active",
            FlatUser.relation.in_(("owner", "tenant")),
        )
        .order_by(FlatUser.pays_bills, FlatUser.relation == "owner", FlatUser.starts_on.desc())
    )
    return {row.flat_id: row.display_name for row in rows}  # the last one wins


async def _late_lines(
    db: AsyncSession, society: Society, flat_ids: Collection[UUID]
) -> defaultdict[UUID, list[BillLine]]:
    """One fee for each monthly bill still unpaid after its due date, charged once ever."""
    lines: defaultdict[UUID, list[BillLine]] = defaultdict(list)
    society_id = society.id
    fee = (await get_settings(db, society_id)).late_fee_paise
    if not fee:
        return lines
    charged = (
        select(BillLine.late_fee_for_bill_id)
        .join(Bill, Bill.id == BillLine.bill_id)
        .where(
            Bill.society_id == society_id,
            Bill.cancelled_at.is_(None),
            BillLine.late_fee_for_bill_id.is_not(None),
        )
    )
    standing = await standings(db, society_id, flat_ids)
    for bill in await db.scalars(
        select(Bill)
        .where(
            Bill.society_id == society_id,
            Bill.flat_id.in_(flat_ids),
            Bill.kind == "monthly",
            Bill.cancelled_at.is_(None),
            Bill.due_on < society_today(society),
            Bill.id.not_in(charged),
        )
        .order_by(Bill.number)
    ):
        if standing[bill.flat_id].paid[bill.id] < bill.total_paise:
            lines[bill.flat_id].append(
                _line("late_fee", f"#{bill.number}", fee, late_fee_for_bill_id=bill.id)
            )
    return lines


def check_month(society: Society, month: date) -> None:
    if month.day != 1:
        raise Unprocessable("invalid_month", "The month must be its first day")
    if abs((month - society_today(society)).days) > 366:
        raise Unprocessable("invalid_month", "Choose a month within a year of today")


def _check_dates(access: Access, body: RunIn) -> None:
    check_month(access.society, body.month)
    if body.due_on < society_today(access.society):
        raise Unprocessable("invalid_due_date", "The due date has already passed")


async def require_charges(db: AsyncSession, society_id: UUID, charge_ids: Collection[UUID]) -> None:
    found = await db.scalars(
        select(ChargeHead.id).where(
            ChargeHead.society_id == society_id,
            ChargeHead.id.in_(charge_ids),
            ChargeHead.is_active.is_(True),
        )
    )
    if set(found) != set(charge_ids):
        raise NotFound("charge_not_found", "Charge not found")


async def billed_flats(
    db: AsyncSession, society_id: UUID, month: date, charge_ids: Collection[UUID]
) -> set[UUID]:
    """Flats that already have one of these charges on a bill for the month."""
    rows = await db.scalars(
        select(Bill.flat_id)
        .join(BillRun, BillRun.id == Bill.run_id)
        .join(BillLine, BillLine.bill_id == Bill.id)
        .where(
            Bill.society_id == society_id,
            Bill.cancelled_at.is_(None),
            BillRun.month == month,
            BillLine.charge_head_id.in_(charge_ids),
        )
    )
    return set(rows)


async def choose_flats(
    db: AsyncSession, society_id: UUID, month: date, charge_ids: Collection[UUID], who: Audience
) -> set[UUID]:
    """A flat is never billed twice for the same charge and month."""
    await require_charges(db, society_id, charge_ids)
    await check_audience(db, society_id, who)
    flat_ids = await flats_in(db, society_id, who)
    if flat_ids & await billed_flats(db, society_id, month, charge_ids):
        raise Conflict("already_billed", "Some of these flats already have this charge this month")
    return flat_ids


def preview_of(drafts: list[Draft], problems: list[PreviewProblem]) -> RunPreview:
    return RunPreview(
        bills=[
            PreviewBill(
                flat_id=d.flat_id,
                flat=d.label,
                billed_to=d.billed_to,
                lines=[LineOut.model_validate(line) for line in d.lines],
                total_paise=d.total,
            )
            for d in drafts
        ],
        problems=problems,
        total_paise=sum(d.total for d in drafts),
    )


async def preview(db: AsyncSession, access: Access, body: RunIn) -> RunPreview:
    _check_dates(access, body)
    flat_ids = await choose_flats(db, access.society.id, body.month, body.charge_ids, body.who)
    return preview_of(*await draft(db, access.society, body.charge_ids, flat_ids))


def check_drafts(drafts: list[Draft], problems: list[PreviewProblem], expected_total: int) -> None:
    """Only what the office looked at is published."""
    if any(p.code == "no_area" for p in problems):
        raise Conflict("bills_have_problems", "Some flats need their area filled in first")
    if not drafts:
        raise Unprocessable("nothing_to_bill", "No flat has a charge")
    if sum(d.total for d in drafts) != expected_total:
        raise Conflict("bills_changed", "Something changed since the preview. Check it again")


async def issue(
    db: AsyncSession, society: Society, run: BillRun, drafts: list[Draft]
) -> list[Bill]:
    society_id = society.id
    number = await next_numbers(db, society_id, "bill", len(drafts))
    today = society_today(society)
    bills = []
    for offset, one in enumerate(drafts):
        bill = Bill(
            id=uuid4(),
            society_id=society_id,
            flat_id=one.flat_id,
            run_id=run.id,
            number=number + offset,
            kind="monthly",
            billed_to_name=one.billed_to,
            issued_on=today,
            due_on=max(run.due_on, today),
            total_paise=one.total,
        )
        bills.append(bill)
    db.add_all(bills)
    await flush_unique(db, "bill_exists", "This flat already has a bill for the month")
    for bill, one in zip(bills, drafts, strict=True):
        for line in one.lines:
            line.society_id, line.bill_id = society_id, bill.id
            db.add(line)
    await cover(db, society_id, [bill.flat_id for bill in bills])
    await tell_new_bills(db, society_id, bills)
    return bills


async def publish(db: AsyncSession, access: Access, body: RunPublish) -> UUID:
    _check_dates(access, body)
    await lock_books(db, access.society.id)
    flat_ids = await choose_flats(db, access.society.id, body.month, body.charge_ids, body.who)
    drafts, problems = await draft(db, access.society, body.charge_ids, flat_ids)
    check_drafts(drafts, problems, body.expected_total_paise)
    run = BillRun(
        id=uuid4(),
        society_id=access.society.id,
        charge_head_ids=sorted(set(body.charge_ids)),
        month=body.month,
        due_on=body.due_on,
        created_by_user_id=access.user.id,
    )
    db.add(run)
    await db.flush()
    await issue(db, access.society, run, drafts)
    audit(
        db,
        access,
        "bills.published",
        "bill_run",
        run.id,
        bills=len(drafts),
        total_paise=body.expected_total_paise,
    )
    await db.commit()
    return run.id


async def issue_again(db: AsyncSession, access: Access, run_id: UUID, flat_id: UUID) -> None:
    """A new bill for one flat in a published month: after a cancelled one, or a late flat."""
    await lock_books(db, access.society.id)
    run = await db.scalar(
        select(BillRun).where(BillRun.society_id == access.society.id, BillRun.id == run_id)
    )
    if run is None:
        raise NotFound("bill_run_not_found", "Month not found")
    await require_flats(db, access.society.id, [flat_id])
    if flat_id in await billed_flats(db, access.society.id, run.month, run.charge_head_ids):
        raise Conflict("bill_exists", "This flat already has a bill for the month")
    drafts, problems = await draft(db, access.society, run.charge_head_ids, [flat_id])
    if any(p.code == "no_area" for p in problems):
        raise Conflict("bills_have_problems", "This flat needs its area filled in first")
    if not drafts:
        raise Unprocessable("nothing_to_bill", "This flat has no charge")
    (bill,) = await issue(db, access.society, run, drafts)
    audit(db, access, "bill.issued", "bill", bill.id, number=bill.number)
    await db.commit()


async def opening_balance(
    db: AsyncSession, access: Access, flat_id: UUID, body: OpeningBalanceIn
) -> None:
    """What the flat owed in the notebook before the app."""
    society_id = access.society.id
    await lock_books(db, society_id)
    await require_flats(db, society_id, [flat_id])
    names = await _billed_to(db, society_id)
    label = (await flat_labels(db, society_id, [flat_id]))[flat_id]
    bill = Bill(
        id=uuid4(),
        society_id=society_id,
        flat_id=flat_id,
        number=await next_numbers(db, society_id, "bill"),
        kind="opening_balance",
        billed_to_name=names.get(flat_id, label),
        issued_on=society_today(access.society),
        due_on=body.due_on,
        total_paise=body.amount_paise,
    )
    db.add(bill)
    await flush_unique(db, "opening_exists", "Cancel the old opening balance first")
    line = _line("opening_balance", "Opening balance", body.amount_paise)
    line.society_id, line.bill_id = society_id, bill.id
    db.add(line)
    await cover(db, society_id, [flat_id])
    audit(db, access, "bill.opening_balance", "bill", bill.id, amount_paise=body.amount_paise)
    await db.commit()


async def cancel(db: AsyncSession, access: Access, bill_id: UUID, reason: str) -> None:
    await lock_books(db, access.society.id)
    bill = await db.scalar(
        select(Bill).where(Bill.society_id == access.society.id, Bill.id == bill_id)
    )
    if bill is None:
        raise NotFound("bill_not_found", "Bill not found")
    if bill.cancelled_at is not None:
        raise Conflict("already_cancelled", "This bill is already cancelled")
    bill.cancelled_at, bill.cancel_reason = utc_now(), reason
    audit(db, access, "bill.cancelled", "bill", bill.id, number=bill.number, reason=reason)
    await db.execute(delete(PaymentBill).where(PaymentBill.bill_id == bill.id))
    await cover(db, access.society.id, [bill.flat_id])
    await db.commit()
