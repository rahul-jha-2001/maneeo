"""What a flat owes: its live bills and payments, and which payment paid which bill."""

from dataclasses import dataclass, field
from datetime import date
from uuid import UUID


@dataclass
class Standing:
    paid: dict[UUID, int] = field(default_factory=dict)  # bill id -> how much of it is paid
    due_paise: int = 0
    credit_paise: int = 0
    oldest_unpaid: date | None = None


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
