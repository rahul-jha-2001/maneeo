"""What residents and the office read. Visitor names are left out on purpose: the inbox
keeps text longer than the society keeps visitor details."""

from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from src.notifications.service import Message, Text, notify
from src.properties.access import flat_user_ids, user_ids_with

_VISITORS = {
    "guest": ("A guest", "एक मेहमान"),
    "delivery": ("A delivery", "एक डिलीवरी"),
    "cab": ("A cab", "एक कैब"),
    "service": ("A service worker", "एक सर्विस कर्मचारी"),
    "daily_help": ("Daily help", "घरेलू सहायक"),
}


def _link(society_id: UUID, visit_id: UUID) -> dict[str, str]:
    return {"screen": "visit", "society_id": str(society_id), "id": str(visit_id)}


async def _send(
    db: AsyncSession,
    society_id: UUID,
    visit_id: UUID,
    user_ids: set[UUID],
    kind: str,
    message: Message,
    *,
    urgent: bool = False,
) -> None:
    await notify(
        db,
        society_id=society_id,
        user_ids=user_ids,
        kind=kind,
        message=message,
        link=_link(society_id, visit_id),
        urgent=urgent,
    )


async def visitor_waiting(
    db: AsyncSession, society_id: UUID, visit_id: UUID, flat_id: UUID, label: str, kind: str
) -> None:
    en, hi = _VISITORS[kind]
    await _send(
        db,
        society_id,
        visit_id,
        await flat_user_ids(db, society_id, [flat_id], approvers_only=True),
        "visitor_waiting",
        Message(
            en=Text("Visitor at the gate", f"{en} is waiting for {label}. Allow them in?"),
            hi=Text("गेट पर मेहमान", f"{label} के लिए {hi} इंतज़ार में है। अंदर आने दें?"),
        ),
        urgent=True,
    )


async def visitor_arrived(
    db: AsyncSession,
    society_id: UUID,
    visit_id: UUID,
    flat_id: UUID,
    label: str,
    kind: str,
    helper_name: str | None,
) -> None:
    en, hi = (helper_name, helper_name) if helper_name else _VISITORS[kind]
    await _send(
        db,
        society_id,
        visit_id,
        await flat_user_ids(db, society_id, [flat_id]),
        "visitor_arrived",
        Message(
            en=Text("Arrived at the gate", f"{en} has arrived for {label}."),
            hi=Text("गेट पर पहुँचे", f"{label} के लिए {hi} आ गए हैं।"),
        ),
    )


async def was_this_your_visitor(
    db: AsyncSession, society_id: UUID, visit_id: UUID, user_ids: set[UUID], label: str
) -> None:
    await _send(
        db,
        society_id,
        visit_id,
        user_ids,
        "visitor_check",
        Message(
            en=Text("Check a visitor", f"Was this your visitor? The guard phoned {label}."),
            hi=Text("मेहमान की पुष्टि करें", f"क्या यह आपका मेहमान था? गार्ड ने {label} को फ़ोन किया था।"),
        ),
    )


async def visit_disputed(db: AsyncSession, society_id: UUID, visit_id: UUID, label: str) -> None:
    await _send(
        db,
        society_id,
        visit_id,
        await user_ids_with(db, society_id, "gate"),
        "visit_disputed",
        Message(
            en=Text("Visitor disputed", f"{label} says an entry was not their visitor."),
            hi=Text("मेहमान पर आपत्ति", f"{label} का कहना है कि वह उनका मेहमान नहीं था।"),
        ),
    )
