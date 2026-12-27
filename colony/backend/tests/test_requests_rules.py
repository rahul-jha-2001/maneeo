from datetime import UTC, datetime, timedelta
from typing import get_args

import pytest

from src.requests.rules import (
    REOPEN_WINDOW,
    Actor,
    can_assign,
    can_comment_internally,
    can_rate,
    can_reopen,
    status_choices,
)
from src.requests.schemas import RequestStatus

NOW = datetime(2026, 12, 27, tzinfo=UTC)
STATUSES: tuple[RequestStatus, ...] = get_args(RequestStatus)
ACTORS = {
    "office": Actor(office=True),
    "worker": Actor(assigned_worker=True),
    "raiser": Actor(raiser=True),
    "flat": Actor(flat_member=True),
    "secretary": Actor(secretary=True),
    "rater": Actor(rater=True),
    "nobody": Actor(),
}

# Status steps by role and current status. Anything not listed is empty.
STEPS: dict[tuple[str, str], set[str]] = {
    ("office", "queued"): {"cancelled"},
    ("office", "assigned"): {"visited", "waiting", "done", "cancelled"},
    ("office", "visited"): {"waiting", "done", "cancelled"},
    ("office", "waiting"): {"visited", "waiting", "done", "cancelled"},
    ("office", "done"): {"closed"},
    ("worker", "assigned"): {"visited", "waiting", "done"},
    ("worker", "visited"): {"waiting", "done"},
    ("worker", "waiting"): {"visited", "waiting", "done"},
    ("raiser", "queued"): {"cancelled"},
    ("raiser", "done"): {"closed"},
    ("flat", "done"): {"closed"},
}
ASSIGN = {("office", s) for s in ("queued", "assigned", "visited", "waiting")}
REOPEN = {(r, s) for r in ("office", "raiser", "flat") for s in ("done", "closed")}
RATE = {("rater", "closed")}
TABLE = [(role, status) for role in ACTORS for status in STATUSES]


@pytest.mark.parametrize(("role", "status"), TABLE)
def test_what_each_role_can_do_in_each_status(role: str, status: RequestStatus) -> None:
    actor = ACTORS[role]
    choices = status_choices(actor, status)
    assert len(choices) == len(set(choices))
    assert set(choices) == STEPS.get((role, status), set())
    assert can_assign(actor, status) is ((role, status) in ASSIGN)
    assert can_reopen(actor, status, NOW - timedelta(days=1), NOW) is ((role, status) in REOPEN)
    assert can_rate(actor, status) is ((role, status) in RATE)
    assert can_comment_internally(actor) is (role == "office")
    assert actor.can_see is (role != "nobody")


@pytest.mark.parametrize(
    ("age", "allowed"), [(REOPEN_WINDOW, True), (REOPEN_WINDOW + timedelta(seconds=1), False)]
)
def test_reopening_stops_after_fourteen_days(age: timedelta, allowed: bool) -> None:
    assert REOPEN_WINDOW == timedelta(days=14)
    assert can_reopen(Actor(office=True), "closed", NOW - age, NOW) is allowed


def test_roles_add_up() -> None:
    both = Actor(assigned_worker=True, raiser=True)
    assert status_choices(both, "done") == ["closed"]
    assert status_choices(both, "assigned") == ["visited", "waiting", "done"]
