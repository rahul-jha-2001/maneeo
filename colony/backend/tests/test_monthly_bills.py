"""Bills for chosen charges, and bills that go out every month by themselves."""

from datetime import date, datetime, timedelta
from typing import Any
from zoneinfo import ZoneInfo

import pytest
from httpx import AsyncClient
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing import schedules
from src.billing.models import Bill, BillRun, BillSchedule
from src.notifications.models import Notification
from src.properties.models import Flat
from tests.test_billing import DUE, MONTH, NEXT_MONTH, Office, make_office
from tests.world import make_world

TODAY = datetime.now(ZoneInfo("Asia/Kolkata")).date()


@pytest.fixture(autouse=True)
def any_hour(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(schedules, "ISSUE_FROM_HOUR", 0)


def monthly(charge: str, first: date = NEXT_MONTH, issue: int = 1, due: int = 10) -> dict[str, Any]:
    return {
        "charge_ids": [charge],
        "first_month": str(first),
        "issue_day": issue,
        "due_day": due,
    }


async def start(office: Office, body: dict[str, Any]) -> Any:
    total = (await office.ok("POST", "/schedules/preview", body))["total_paise"]
    return await office.ok("POST", "/schedules", {**body, "expected_total_paise": total})


async def test_a_one_time_bill_covers_only_the_chosen_charges(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    world = office.world
    care = await office.charge("Maintenance", "per_flat", 100000)
    paint = await office.charge("Painting", "per_flat", 50000)
    parking = await office.charge("Parking", "chosen_flats", 20000)
    await office.ok("PUT", f"/charges/{parking}/flats/{world.a102}", {"amount_paise": 20000})
    body = {"month": str(MONTH), "due_on": str(DUE)}

    async def bill(charge: str, total: int) -> Any:
        one = {**body, "charge_ids": [charge], "expected_total_paise": total}
        return await office.ok("POST", "/months", one)

    await bill(care, 300000)
    # The other flats are not a problem: this charge was never meant for them.
    preview = await office.ok("POST", "/months/preview", {**body, "charge_ids": [parking]})
    assert (len(preview["bills"]), preview["problems"]) == (1, [])
    runs = await bill(paint, 150000)
    assert [(r["charges"], r["is_recurring"]) for r in runs] == [
        (["Painting"], False),
        (["Maintenance"], False),
    ]
    both = {**body, "charge_ids": [paint, parking]}
    await office.refused("already_billed", "POST", "/months/preview", both)
    assert (await office.flat(world.a101))["due_paise"] == 150000


async def test_starting_monthly_bills(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    care = await office.charge("Maintenance", "per_flat", 100000)
    late = str((MONTH - timedelta(days=1)).replace(day=1))
    for code, wrong in (
        ("invalid_month", {"first_month": late}),
        ("invalid_due_date", {"issue_day": 11}),
    ):
        await office.refused(code, "POST", "/schedules/preview", {**monthly(care), **wrong})
    await office.refused(
        "bills_changed", "POST", "/schedules", {**monthly(care), "expected_total_paise": 5}
    )
    (made,) = await start(office, monthly(care))
    assert (made["charges"], made["total_paise"]) == (["Maintenance"], 300000)
    assert made["next_issue_on"] == str(NEXT_MONTH)
    await schedules.issue_monthly_bills(db)
    assert (await db.scalars(select(BillRun))).all() == []  # its day has not come
    await office.refused("already_recurring", "POST", "/schedules/preview", monthly(care))
    for who in (office.world.manager, office.world.owner):
        assert (await office.call("GET", "/schedules", who=who)).status_code == 403
        stop = await office.call("POST", f"/schedules/{made['id']}/stop", who=who)
        assert stop.status_code == 403
    await office.ok("POST", f"/schedules/{made['id']}/stop")
    assert await office.ok("GET", "/schedules") == []
    await office.ok("POST", "/schedules/preview", monthly(care))


async def test_bills_go_out_every_month_once(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    care = await office.charge("Maintenance", "per_flat", 100000)
    # Its day this month has come, so the first bills go out at once.
    (made,) = await start(office, monthly(care, MONTH, 1, 8))
    (run,) = await office.ok("GET", "/months")
    assert (run["is_recurring"], run["bills"], run["month"]) == (True, 3, str(MONTH))
    # Late, but with the same seven days to pay.
    assert run["due_on"] == str(TODAY + timedelta(days=7))
    assert made["next_issue_on"] == str(NEXT_MONTH)

    # As if two months had gone by with the server off. A new rate applies by itself.
    older = (MONTH - timedelta(days=1)).replace(day=1)
    oldest = (older - timedelta(days=1)).replace(day=1)
    await db.execute(update(BillSchedule).values(next_month=oldest))
    await db.commit()
    await office.ok("PATCH", f"/charges/{care}", {"rate_paise": 120000})
    for _ in range(2):
        await schedules.issue_monthly_bills(db)
    months = [r["month"] for r in await office.ok("GET", "/months")]
    assert months == [str(MONTH), str(older), str(oldest)]
    assert (await office.flat(world.a101))["due_paise"] == 340000

    await office.ok("POST", f"/schedules/{made['id']}/stop")
    await db.execute(
        update(BillSchedule).values(next_month=(oldest - timedelta(days=1)).replace(day=1))
    )
    await db.commit()
    await schedules.issue_monthly_bills(db)
    assert len((await db.scalars(select(BillRun))).all()) == 3


async def test_a_flat_is_never_billed_twice_and_a_missing_area_is_told(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    world = office.world
    await db.execute(update(Flat).values(area_sqft=1000))
    await db.commit()
    care = await office.charge("Maintenance", "per_sqft", 200)
    await start(office, monthly(care))
    # Billed by hand for that month already, then one of those bills is cancelled.
    by_hand = {"charge_ids": [care], "month": str(MONTH), "due_on": str(DUE)}
    (run,) = await office.ok("POST", "/months", {**by_hand, "expected_total_paise": 600000})
    for flat in (world.a102, world.b201):
        bill = (await office.flat(flat))["bills"][0]
        await office.ok("POST", f"/bills/{bill['id']}/cancel", {"reason": "Wrong"})
    await db.execute(update(Flat).where(Flat.id == world.b201).values(area_sqft=None))
    await db.execute(update(BillSchedule).values(next_month=MONTH))
    await db.commit()
    assert (await office.ok("GET", "/schedules"))[0]["problems"][0]["code"] == "no_area"
    await schedules.issue_monthly_bills(db)

    live = (await db.scalars(select(Bill.flat_id).where(Bill.cancelled_at.is_(None)))).all()
    assert sorted(live) == sorted([world.a101, world.a102])
    told = await db.scalars(
        select(Notification.user_id).where(Notification.kind == "bills_missing")
    )
    assert set(told) == {world.admin.user_id}

    # Both sets of bills for the month refuse a second bill for the flat that has one.
    for r in await office.ok("GET", "/months"):
        again = {"flat_id": str(world.a102)}
        await office.refused("bill_exists", "POST", f"/months/{r['id']}/bills", again)
    await db.execute(update(Flat).values(area_sqft=500))
    await db.commit()
    dues = await office.ok("POST", f"/months/{run['id']}/bills", {"flat_id": str(world.b201)})
    assert dues["due_paise"] == 100000


async def test_not_before_nine(
    client: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    office = await make_office(client, db)
    care = await office.charge("Maintenance", "per_flat", 100000)
    await start(office, monthly(care))
    await db.execute(update(BillSchedule).values(next_month=MONTH))
    await db.commit()
    monkeypatch.setattr(schedules, "ISSUE_FROM_HOUR", 24)
    await schedules.issue_monthly_bills(db)
    assert (await db.scalars(select(BillRun))).all() == []


async def test_bills_for_a_block_or_some_flats(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    other = await make_world(db, "91111111")
    care = await office.charge("Maintenance", "per_flat", 100000)
    body = {"charge_ids": [care], "month": str(MONTH), "due_on": str(DUE)}

    async def flats(who: dict[str, Any]) -> list[str]:
        seen = await office.ok("POST", "/months/preview", {**body, "who": who})
        return [b["flat"] for b in seen["bills"]]

    a, b201 = str(world.block_a), str(world.b201)
    leave_out = {"excluded_flat_ids": [str(world.a102)]}
    assert await flats({"scope": "all", **leave_out}) == ["A-101", "B-201"]
    assert await flats({"scope": "blocks", "block_ids": [a]}) == ["A-101", "A-102"]
    mixed = {"scope": "blocks", "block_ids": [a], "flat_ids": [b201], **leave_out}
    assert await flats(mixed) == ["A-101", "B-201"]
    assert await flats({"scope": "flats", "flat_ids": [b201]}) == ["B-201"]
    for wrong in ({"scope": "blocks"}, {"scope": "flats"}, {"scope": "all", "flat_ids": [b201]}):
        bad = await office.call("POST", "/months/preview", {**body, "who": wrong})
        assert bad.status_code == 422
    for code, foreign in (
        ("block_not_found", {"scope": "blocks", "block_ids": [str(other.block_a)]}),
        ("flat_not_found", {"scope": "flats", "flat_ids": [str(other.a101)]}),
    ):
        await office.refused(code, "POST", "/months/preview", {**body, "who": foreign})

    # One block after the other is fine. The same flat twice is not.
    first = {**body, "who": {"scope": "blocks", "block_ids": [a]}, "expected_total_paise": 200000}
    (run,) = await office.ok("POST", "/months", first)
    await office.refused("already_billed", "POST", "/months/preview", body)
    assert await flats({"scope": "flats", "flat_ids": [b201]}) == ["B-201"]

    # Include a flat later, and leave one out again.
    path = f"/months/{run['id']}/bills"
    await office.ok("POST", path, {"flat_id": b201})
    bills = await office.ok("GET", path)
    assert [b["flat"] for b in bills] == ["A-101", "A-102", "B-201"]
    await office.pay(world.a102, 100000)
    await office.ok("POST", f"/bills/{bills[1]['id']}/cancel", {"reason": "Left out"})
    assert [b["flat"] for b in await office.ok("GET", path)] == ["A-101", "B-201"]
    assert (await office.flat(world.a102))["credit_paise"] == 100000
    assert (await office.call("GET", path, who=world.owner)).status_code == 403
    assert (await office.call("GET", "/flats", who=world.owner)).status_code == 403
    assert [f["block"] for f in await office.ok("GET", "/flats")] == ["A", "A", "B"]


async def test_changing_who_gets_the_monthly_bill(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    care = await office.charge("Maintenance", "per_flat", 100000)
    in_a = {"scope": "blocks", "block_ids": [str(world.block_a)]}
    in_b = {"scope": "blocks", "block_ids": [str(world.block_b)]}
    (one,) = await start(office, {**monthly(care), "who": in_a})
    assert (one["bills"], one["who"]["scope"]) == (2, "blocks")
    # The other block can have its own days.
    await start(office, {**monthly(care, issue=5), "who": in_b})
    path = f"/schedules/{one['id']}"
    both = {**in_a, "flat_ids": [str(world.b201)]}
    await office.refused("already_recurring", "PATCH", path, {"who": both})
    less = {**in_a, "excluded_flat_ids": [str(world.a101)]}
    changed = await office.ok("PATCH", path, {"who": less})
    assert [s["bills"] for s in changed] == [1, 1]
    assert (await office.call("PATCH", path, {"who": less}, world.owner)).status_code == 403

    # A flat added to the block later is billed too.
    db.add(Flat(society_id=world.society_id, block_id=world.block_a, number="103"))
    await db.execute(update(BillSchedule).values(next_month=MONTH, issue_day=1))
    await db.commit()
    await schedules.issue_monthly_bills(db)
    sent = [r["bills"] for r in await office.ok("GET", "/months")]
    assert sorted(sent) == [1, 2]
    assert (await office.flat(world.a101))["bills"] == []
    await office.ok("POST", f"{path}/stop")
    await office.refused("bill_schedule_stopped", "PATCH", path, {"who": in_a})
