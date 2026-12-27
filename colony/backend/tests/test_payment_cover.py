"""Which bills each payment paid, and who may see that."""

import asyncio
import importlib.util
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any
from uuid import UUID
from zoneinfo import ZoneInfo

from httpx import AsyncClient
from sqlalchemy import delete, select, text, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import PaymentBill
from src.properties.models import FlatUser
from tests.test_billing import Office, make_office
from tests.world import World

TODAY = datetime.now(ZoneInfo("Asia/Kolkata")).date()
MONTH = TODAY.replace(day=1)
NEXT_MONTH = (MONTH + timedelta(days=32)).replace(day=1)
DUE = TODAY + timedelta(days=10)


async def two_bills(office: Office) -> str:
    """Two months of 1000 rupees for every flat: A-101 gets bills 1 and 4."""
    head = await office.charge("Maintenance", "per_flat", 100000)
    await office.publish(MONTH, DUE)
    await office.publish(NEXT_MONTH, DUE + timedelta(days=30))
    return head


def covered(payment: Any) -> list[tuple[int, int]]:
    return [(b["number"], b["amount_paise"]) for b in payment["bills"]]


async def paid(office: Office, flat: UUID) -> dict[int, int]:
    return {b["number"]: b["paid_paise"] for b in (await office.flat(flat))["bills"]}


async def test_a_payment_over_two_bills(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    a101 = office.world.a101
    await two_bills(office)
    first = await office.pay(a101, 150000)
    assert covered(first) == [(1, 100000), (4, 50000)]
    second = await office.pay(a101, 70000)
    assert covered(second) == [(4, 50000)]
    dues = await office.flat(a101)
    assert (dues["due_paise"], dues["credit_paise"]) == (0, 20000)
    newest = dues["bills"][0]
    assert [(p["receipt_number"], p["amount_paise"]) for p in newest["payments"]] == [
        (1, 50000),
        (2, 50000),
    ]
    listed = (await office.ok("GET", "/payments"))["items"]
    assert [covered(p) for p in listed] == [covered(second), covered(first)]


async def test_credit_is_used_by_the_next_bill(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    await office.pay(world.a101, 30000)
    await office.pay(world.b201, 250000)
    await office.charge("Maintenance", "per_flat", 100000)
    await office.publish()
    assert await paid(office, world.a101) == {1: 30000}
    assert (await office.flat(world.b201))["credit_paise"] == 150000
    old = {"amount_paise": 40000, "due_on": str(TODAY - timedelta(days=60))}
    dues = await office.ok("POST", f"/flats/{world.b201}/opening-balance", old)
    assert (dues["due_paise"], dues["credit_paise"]) == (0, 110000)


async def test_reversing_frees_the_bill_for_other_money(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    a101 = office.world.a101
    await office.charge("Maintenance", "per_flat", 100000)
    await office.publish()
    small = await office.pay(a101, 40000)
    large = await office.pay(a101, 100000)  # 600 rupees to the bill, 400 over
    gone = await office.ok("POST", f"/payments/{small['id']}/reverse", {"reason": "Wrong flat"})
    assert gone["bills"] == []
    # The money that was over goes to the same bill it had already part paid.
    dues = await office.flat(a101)
    (bill,) = dues["bills"]
    assert (bill["paid_paise"], dues["due_paise"], dues["credit_paise"]) == (100000, 0, 0)
    assert [(p["payment_id"], p["amount_paise"]) for p in bill["payments"]] == [
        (large["id"], 100000)
    ]


async def test_a_cancelled_bill_gives_its_money_to_the_next(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    a101 = office.world.a101
    await two_bills(office)
    await office.pay(a101, 120000)
    first = next(b for b in (await office.flat(a101))["bills"] if b["number"] == 1)
    await office.ok("POST", f"/bills/{first['id']}/cancel", {"reason": "Wrong"})
    dues = await office.flat(a101)
    assert await paid(office, a101) == {4: 100000, 1: 0}
    assert (dues["due_paise"], dues["credit_paise"]) == (0, 20000)
    assert covered(dues["payments"][0]) == [(4, 100000)]


async def test_two_payments_at_once_never_pay_a_bill_twice(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    a101 = office.world.a101
    await two_bills(office)
    await asyncio.gather(*(office.pay(a101, 80000) for _ in range(3)))
    dues = await office.flat(a101)
    assert await paid(office, a101) == {1: 100000, 4: 100000}
    assert (dues["due_paise"], dues["credit_paise"]) == (0, 40000)
    assert sum(b["amount_paise"] for p in dues["payments"] for b in p["bills"]) == 200000


async def move_in(db: AsyncSession, world: World) -> tuple[date, date]:
    """A-101's owner arrives after the first bill and payment; returns the two days."""
    before, since = TODAY - timedelta(days=40), TODAY - timedelta(days=20)
    await db.execute(
        update(FlatUser).where(FlatUser.id == world.owner.link_id).values(starts_on=since)
    )
    await db.commit()
    return before, since


async def test_a_new_household_sees_dues_but_not_old_payments(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    world = office.world
    before, since = await move_in(db, world)
    await two_bills(office)
    await office.pay(world.a101, 100000, received_on=str(before))  # pays bill 1
    await office.pay(world.a101, 30000, received_on=str(since))  # part of bill 4
    opening = {"amount_paise": 5000, "due_on": str(before)}
    await office.ok("POST", f"/flats/{world.a101}/opening-balance", opening)
    await db.execute(text("SET LOCAL session_replication_role = replica"))
    await db.execute(text("UPDATE colony.bills SET issued_on = :day"), {"day": before})
    await db.commit()

    # Paid and old: hidden. Old and unpaid: shown.
    mine = await office.flat(world.a101, world.owner)
    assert [b["number"] for b in mine["bills"]] == [4, 7]
    assert [p["receipt_number"] for p in mine["payments"]] == [2]
    assert [p["receipt_number"] for p in mine["bills"][0]["payments"]] == [2]
    assert mine["due_paise"] == 75000
    everything = await office.flat(world.a101)
    assert [b["number"] for b in everything["bills"]] == [4, 1, 7]
    assert [p["receipt_number"] for p in everything["payments"]] == [2, 1]

    # Family see what the head of their household sees, whenever they were added.
    family = {
        "flat_id": str(world.a101),
        "name": "Ona",
        "phone": "9000000099",
        "relation": "family",
        "sees_bills": True,
    }
    added = await client.post(f"{world.url}/flat-users", json=family, headers=world.admin.headers)
    assert added.status_code == 201, added.text
    ona = {"Authorization": "Bearer fake-token:919000000099:+919000000099"}
    assert (await client.post("/api/auth/session", headers=ona)).status_code == 200
    theirs = await client.get(f"{world.url}/billing/flats/{world.a101}", headers=ona)
    assert theirs.json()["bills"] == mine["bills"]
    assert theirs.json()["payments"] == mine["payments"]


async def test_the_migration_fills_old_payments_the_same_way(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    world = office.world
    await two_bills(office)
    for amount in (30000, 90000, 200000):
        await office.pay(world.a101, amount)
    wrong = await office.pay(world.b201, 100000)
    await office.ok("POST", f"/payments/{wrong['id']}/reverse", {"reason": "Wrong"})
    await office.pay(world.b201, 150000)

    async def rows() -> set[tuple[UUID, UUID, int]]:
        found = await db.scalars(select(PaymentBill).execution_options(populate_existing=True))
        return {(r.payment_id, r.bill_id, r.amount_paise) for r in found}

    live = await rows()
    path = Path(__file__).parents[1] / "alembic/versions/0011_cover_parking_attendance.py"
    spec = importlib.util.spec_from_file_location("migration_0011", path)
    assert spec is not None and spec.loader is not None
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    await db.execute(delete(PaymentBill))
    await db.execute(text(migration.FILL_PAYMENT_BILLS))
    assert len(live) == 6 and await rows() == live
