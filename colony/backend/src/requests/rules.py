"""Who may do what to a request. Used both to enforce and to build ``allowed``."""

from dataclasses import astuple, dataclass
from datetime import datetime, timedelta
from typing import get_args

from src.requests.schemas import RequestStatus

OPEN: tuple[RequestStatus, ...] = ("queued", "assigned", "visited", "waiting")
IN_PROGRESS: tuple[RequestStatus, ...] = ("assigned", "visited", "waiting")
FINISHED: tuple[RequestStatus, ...] = ("done", "closed", "cancelled")
REOPEN_WINDOW = timedelta(days=14)

_WORK: dict[str, tuple[RequestStatus, ...]] = {
    "assigned": ("visited", "waiting", "done"),
    "visited": ("waiting", "done"),
    "waiting": ("visited", "waiting", "done"),
}


@dataclass(frozen=True)
class Actor:
    """What one person is to one request."""

    office: bool = False
    assigned_worker: bool = False
    raiser: bool = False
    flat_member: bool = False
    secretary: bool = False
    rater: bool = False  # the work was done for them

    @property
    def can_see(self) -> bool:
        return any(astuple(self))

    @property
    def sees_internal(self) -> bool:
        return self.office or self.assigned_worker


ANYONE = Actor(True, True, True, True, True, True)


def status_choices(actor: Actor, status: str) -> list[RequestStatus]:
    choices: set[RequestStatus] = set()
    if actor.office or actor.assigned_worker:
        choices.update(_WORK.get(status, ()))
    if actor.office and status in OPEN:
        choices.add("cancelled")
    if actor.raiser and status == "queued":
        choices.add("cancelled")
    if (actor.office or actor.raiser or actor.flat_member) and status == "done":
        choices.add("closed")
    return [choice for choice in get_args(RequestStatus) if choice in choices]


def can_assign(actor: Actor, status: str) -> bool:
    return actor.office and status in OPEN


def may_reopen(actor: Actor) -> bool:
    return actor.office or actor.raiser or actor.flat_member


def can_reopen(actor: Actor, status: str, done_at: datetime | None, now: datetime) -> bool:
    return (
        may_reopen(actor)
        and status in ("done", "closed")
        and done_at is not None
        and now - done_at <= REOPEN_WINDOW
    )


def can_rate(actor: Actor, status: str) -> bool:
    return actor.rater and status == "closed"


def can_comment_internally(actor: Actor) -> bool:
    return actor.office
