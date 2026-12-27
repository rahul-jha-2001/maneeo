from collections import defaultdict
from collections.abc import Collection, Sequence
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill, Payment
from src.billing.money import rupees
from src.notifications.service import Message, Text, notify
from src.properties.models import Membership, Occupancy


async def _payers(
    db: AsyncSession, society_id: UUID, flat_ids: Collection[UUID]
) -> dict[UUID, set[UUID]]:
    people: defaultdict[UUID, set[UUID]] = defaultdict(set)
    for flat_id, user_id in await db.execute(
        select(Occupancy.flat_id, Occupancy.user_id).where(
            Occupancy.society_id == society_id,
            Occupancy.flat_id.in_(flat_ids),
            Occupancy.status == "active",
            Occupancy.sees_bills.is_(True),
        )
    ):
        if user_id is not None:
            people[flat_id].add(user_id)
    return people


def _link(society_id: UUID, flat_id: UUID) -> dict[str, str]:
    return {"screen": "dues", "society_id": str(society_id), "id": str(flat_id)}


async def tell_new_bills(db: AsyncSession, society_id: UUID, bills: Sequence[Bill]) -> None:
    payers = await _payers(db, society_id, {b.flat_id for b in bills})
    for bill in bills:
        amount, due = rupees(bill.total_paise), f"{bill.due_on:%d/%m/%Y}"
        await notify(
            db,
            society_id=society_id,
            user_ids=payers.get(bill.flat_id, set()),
            kind="bill_new",
            message=Message(
                en=Text("New maintenance bill", f"{amount}, due by {due}"),
                hi=Text("नया मेंटेनेंस बिल", f"{amount}, {due} तक भरें"),
            ),
            link=_link(society_id, bill.flat_id),
        )


async def tell_not_billed(db: AsyncSession, society_id: UUID, flats: Sequence[str]) -> None:
    office = await db.scalars(
        select(Membership.user_id).where(
            Membership.society_id == society_id,
            Membership.status == "active",
            Membership.role.in_(("admin", "treasurer")),
        )
    )
    names = ", ".join(flats[:5]) + (f" +{len(flats) - 5}" if len(flats) > 5 else "")
    await notify(
        db,
        society_id=society_id,
        user_ids={user_id for user_id in office if user_id is not None},
        kind="bills_missing",
        message=Message(
            en=Text("Some flats got no bill", f"Fill in the area, then issue the bill: {names}"),
            hi=Text("कुछ फ्लैट का बिल नहीं बना", f"एरिया भरें, फिर बिल जारी करें: {names}"),
        ),
        link={},  # the area is filled in on the office website
    )


async def tell_payment(db: AsyncSession, payment: Payment, *, reversed_: bool = False) -> None:
    payers = await _payers(db, payment.society_id, {payment.flat_id})
    amount, number = rupees(payment.amount_paise), payment.receipt_number
    if reversed_:
        message = Message(
            en=Text("Payment entry cancelled", f"Receipt {number}, {amount}"),
            hi=Text("भुगतान की एंट्री रद्द हुई", f"रसीद {number}, {amount}"),
        )
    else:
        message = Message(
            en=Text("Payment received", f"{amount}. Receipt {number}"),
            hi=Text("भुगतान मिल गया", f"{amount}। रसीद {number}"),
        )
    await notify(
        db,
        society_id=payment.society_id,
        user_ids=payers.get(payment.flat_id, set()),
        kind="payment_reversed" if reversed_ else "payment_received",
        message=message,
        link=_link(payment.society_id, payment.flat_id),
    )
