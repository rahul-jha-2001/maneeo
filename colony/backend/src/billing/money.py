"""What a flat owes. Always worked out from its bills and payments, never stored, so it
cannot disagree with them."""

from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date
from uuid import UUID


@dataclass(frozen=True)
class Owed:
    bill_id: UUID
    number: int
    due_on: date
    total_paise: int


@dataclass(frozen=True)
class Standing:
    paid: dict[UUID, int]  # bill id -> how much of it is settled
    due_paise: int
    credit_paise: int
    oldest_unpaid: date | None


def settle(bills: Iterable[Owed], paid_paise: int) -> Standing:
    """Payments settle the oldest bill first. Anything left over is credit."""
    left, due, oldest = paid_paise, 0, None
    paid: dict[UUID, int] = {}
    for bill in sorted(bills, key=lambda b: (b.due_on, b.number)):
        part = min(left, bill.total_paise)
        paid[bill.bill_id] = part
        left -= part
        if part < bill.total_paise:
            due += bill.total_paise - part
            oldest = oldest or bill.due_on
    return Standing(paid, due, left, oldest)


def rupees(paise: int) -> str:
    """₹1,23,456.50, with Indian commas."""
    whole, part = divmod(paise, 100)
    digits = str(whole)
    head, tail = digits[:-3], digits[-3:]
    groups: list[str] = []
    while head:
        groups.insert(0, head[-2:])
        head = head[:-2]
    return "₹" + ",".join([*groups, tail]) + (f".{part:02d}" if part else "")
