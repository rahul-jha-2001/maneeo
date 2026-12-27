import asyncio
import csv
import io
from datetime import date, timedelta
from typing import Any
from urllib.parse import quote
from uuid import UUID, uuid4

import pytest
from httpx import AsyncClient, Response
from sqlalchemy import select, text, update
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill, BillLine, BillRun
from src.billing.money import Owed, rupees, settle
from src.notifications.models import Notification
from src.properties.models import Flat, Membership
from tests.world import Person, World, make_world

TODAY = date.today()
MONTH = TODAY.replace(day=1)
NEXT_MONTH = (MONTH + timedelta(days=32)).replace(day=1)
DUE = TODAY + timedelta(days=10)


class Office:
    """Calls the billing routes, as the admin unless told otherwise."""

    def __init__(self, client: AsyncClient, world: World) -> None:
        self.client, self.world = client, world

    async def call(
        self, method: str, path: str, body: Any = None, who: Person | None = None
    ) -> Response:
        headers = (who or self.world.admin).headers
        url = f"{self.world.url}/billing{path}"
        return await self.client.request(method, url, json=body, headers=headers)

    async def ok(self, method: str, path: str, body: Any = None, who: Person | None = None) -> Any:
        response = await self.call(method, path, body, who)
        assert response.is_success, response.text
        return response.json() if response.content else None

    async def refused(self, code: str, method: str, path: str, body: Any = None) -> None:
        response = await self.call(method, path, body)
        assert not response.is_success and response.json()["error"]["code"] == code, response.text

    async def charge(self, name: str, basis: str, rate: int) -> str:
        body = {"name": name, "basis": basis, "rate_paise": rate}
        return str((await self.ok("POST", "/charges", body))["id"])

    async def run_body(self, month: date = MONTH, due: date = DUE) -> dict[str, Any]:
        """Every charge there is."""
        charges = [c["id"] for c in await self.ok("GET", "/charges")]
        return {"charge_ids": charges, "month": str(month), "due_on": str(due)}

    async def publish(self, month: date = MONTH, due: date = DUE) -> Any:
        body = await self.run_body(month, due)
        total = (await self.ok("POST", "/months/preview", body))["total_paise"]
        return await self.ok("POST", "/months", {**body, "expected_total_paise": total})

    async def pay(self, flat: UUID, amount: int, **extra: Any) -> Any:
        return await self.ok("POST", "/payments", payment(flat, amount, **extra))

    async def flat(self, flat: UUID, who: Person | None = None) -> Any:
        return await self.ok("GET", f"/flats/{flat}", who=who)


def payment(flat: UUID, amount: int, **extra: Any) -> dict[str, Any]:
    return {
        "id": str(uuid4()),
        "flat_id": str(flat),
        "method": "cash",
        "amount_paise": amount,
        "received_on": str(TODAY),
        **extra,
    }


async def make_office(client: AsyncClient, db: AsyncSession) -> Office:
    return Office(client, await make_world(db))


async def make_overdue(db: AsyncSession) -> None:
    """Move every due date into the past, which the database normally refuses."""
    await db.execute(text("SET LOCAL session_replication_role = replica"))
    await db.execute(update(Bill).values(due_on=TODAY - timedelta(days=5)))
    await db.commit()


def test_payments_settle_the_oldest_bill_first() -> None:
    old = Owed(uuid4(), 1, date(2026, 1, 10), 1000)
    new = Owed(uuid4(), 2, date(2026, 2, 10), 1000)
    part = settle([new, old], 1300)
    assert part.paid == {old.bill_id: 1000, new.bill_id: 300}
    assert (part.due_paise, part.credit_paise, part.oldest_unpaid) == (700, 0, new.due_on)
    over = settle([old], 1500)
    assert (over.due_paise, over.credit_paise, over.oldest_unpaid) == (0, 500, None)


def test_rupees() -> None:
    assert rupees(12345650) == "₹1,23,456.50"
    assert rupees(99900) == "₹999"
    assert rupees(1000000000) == "₹1,00,00,000"


async def test_who_sees_money(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    other = await make_world(db, "91111111")
    for who in (world.admin, world.builder):
        await office.ok("GET", "/dues", who=who)
    outsiders = (world.manager, world.secretary, world.worker, world.owner)
    for who in outsiders:
        for path in ("/dues", "/charges", "/payments", "/months", "/settings", "/dues/export"):
            assert (await office.call("GET", path, who=who)).status_code == 403
    assert (await office.call("GET", "/dues", who=other.admin)).status_code == 404
    head = {"name": "Water", "basis": "per_flat", "rate_paise": 100}
    for who in (world.builder, *outsiders):
        assert (await office.call("POST", "/charges", head, who)).status_code == 403
        body = payment(world.a101, 100)
        assert (await office.call("POST", "/payments", body, who)).status_code == 403
    # The treasurer has full money access.
    await db.execute(
        update(Membership).where(Membership.id == world.manager.link_id).values(role="treasurer")
    )
    await db.commit()
    await office.ok("POST", "/charges", head, world.manager)


async def test_residents_see_only_their_own_dues(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    await office.ok("PUT", "/settings", {"how_to_pay": "UPI: society@bank"})
    await office.charge("Maintenance", "per_flat", 200000)
    await office.publish()
    await office.pay(world.a102, 50000)
    mine = await office.flat(world.a102, world.landlord)
    assert (mine["due_paise"], mine["how_to_pay"]) == (150000, "UPI: society@bank")
    # Staff names stay in the office.
    assert mine["bills"][0]["billed_to"] is None and mine["payments"][0]["recorded_by"] is None
    # The tenant has bills switched off; the neighbour is in another flat.
    for who in (world.tenant, world.neighbour, world.manager, world.worker):
        assert (await office.call("GET", f"/flats/{world.a102}", who=who)).status_code == 404

    told = await db.execute(
        select(Notification.user_id, Notification.kind).where(
            Notification.kind.in_(["bill_new", "payment_received"])
        )
    )
    assert {tuple(row) for row in told} == {
        (world.owner.user_id, "bill_new"),
        (world.landlord.user_id, "bill_new"),
        (world.neighbour.user_id, "bill_new"),
        (world.landlord.user_id, "payment_received"),
    }


async def test_the_three_ways_to_charge(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    await db.execute(update(Flat).where(Flat.id != world.b201).values(area_sqft=1000))
    await db.commit()
    await office.charge("Water", "per_flat", 30000)
    area = await office.charge("Maintenance", "per_sqft", 250)
    parking = await office.charge("Parking", "chosen_flats", 50000)
    await office.ok("PUT", f"/charges/{parking}/flats/{world.a102}", {"amount_paise": 60000})

    body = await office.run_body()
    preview = await office.ok("POST", "/months/preview", body)
    assert [(p["flat_id"], p["code"]) for p in preview["problems"]] == [
        (str(world.b201), "no_area")
    ]
    total = preview["total_paise"]
    await office.refused(
        "bills_have_problems", "POST", "/months", {**body, "expected_total_paise": total}
    )
    # A fixed amount for that flat is as good as an area.
    await office.ok("PUT", f"/charges/{area}/flats/{world.b201}", {"amount_paise": 180000})
    preview = await office.ok("POST", "/months/preview", body)
    assert preview["problems"] == []
    assert {b["flat_id"]: b["total_paise"] for b in preview["bills"]} == {
        str(world.a101): 280000,
        str(world.a102): 340000,
        str(world.b201): 210000,
    }
    assert preview["bills"][0]["billed_to"] == "Omkar Owner"
    assert preview["bills"][1]["billed_to"] == "Lata Landlord"
    await office.refused(
        "bills_changed", "POST", "/months", {**body, "expected_total_paise": total}
    )
    (run,) = await office.publish()
    assert (run["bills"], run["total_paise"], run["paid_paise"]) == (3, 830000, 0)
    await office.refused("already_billed", "POST", "/months/preview", body)

    # A new rate is for the next bills only.
    await office.ok("PATCH", f"/charges/{area}", {"rate_paise": 300})
    assert (await office.flat(world.a101))["due_paise"] == 280000


async def test_two_people_publish_at_once(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    await office.charge("Maintenance", "per_flat", 100000)
    body = {**await office.run_body(), "expected_total_paise": 300000}
    results = await asyncio.gather(*(office.call("POST", "/months", body) for _ in range(3)))
    assert sorted(r.status_code for r in results) == [201, 409, 409]
    numbers = (await db.scalars(select(Bill.number).order_by(Bill.number))).all()
    assert numbers == [1, 2, 3]


async def test_a_wrong_bill_is_cancelled_and_issued_again(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    world = office.world
    head = await office.charge("Maintenance", "per_flat", 100000)
    (run,) = await office.publish()
    again = {"flat_id": str(world.a101)}
    await office.refused("bill_exists", "POST", f"/months/{run['id']}/bills", again)
    bill = (await office.flat(world.a101))["bills"][0]
    await office.ok("POST", f"/bills/{bill['id']}/cancel", {"reason": "Wrong amount"})
    await office.refused(
        "already_cancelled", "POST", f"/bills/{bill['id']}/cancel", {"reason": "Again"}
    )
    await office.ok("PUT", f"/charges/{head}/flats/{world.a101}", {"amount_paise": 80000})
    dues = await office.ok("POST", f"/months/{run['id']}/bills", again)
    assert dues["due_paise"] == 80000
    assert [b["number"] for b in dues["bills"]] == [4, 1]
    # The resident is not confused by the cancelled one.
    assert [b["number"] for b in (await office.flat(world.a101, world.owner))["bills"]] == [4]


async def test_paying_and_a_wrong_entry(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    await office.charge("Maintenance", "per_flat", 100000)
    await office.publish()
    await office.publish(NEXT_MONTH, DUE + timedelta(days=30))
    body = payment(world.a101, 150000, method="upi", reference="UTR123")
    results = await asyncio.gather(*(office.call("POST", "/payments", body) for _ in range(3)))
    assert [r.status_code for r in results] == [201] * 3
    assert {r.json()["receipt_number"] for r in results} == {1}
    await office.refused("id_taken", "POST", "/payments", {**body, "amount_paise": 5})
    dues = await office.flat(world.a101)
    assert [b["paid_paise"] for b in dues["bills"]] == [50000, 100000]  # newest first
    assert (await office.ok("GET", "/months"))[1]["paid_paise"] == 100000

    paid = await office.ok("POST", f"/payments/{body['id']}/reverse", {"reason": "Wrong flat"})
    assert paid["reversal_reason"] == "Wrong flat"
    await office.refused(
        "already_reversed", "POST", f"/payments/{body['id']}/reverse", {"reason": "Again"}
    )
    assert (await office.flat(world.a101))["due_paise"] == 200000
    assert (await office.pay(world.b201, 250000))["receipt_number"] == 2
    assert (await office.flat(world.b201))["credit_paise"] == 50000

    page = await office.ok("GET", "/payments?limit=1")
    rest = await office.ok("GET", f"/payments?limit=1&before={quote(page['next_before'])}")
    assert [p["receipt_number"] for p in page["items"] + rest["items"]] == [2, 1]


async def test_payment_rules(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    other = await make_world(db, "91111111")
    flat = office.world.a101
    tomorrow = str(TODAY + timedelta(days=2))
    for code, body in (
        ("reference_required", payment(flat, 100, method="cheque")),
        ("future_date", payment(flat, 100, received_on=tomorrow)),
    ):
        await office.refused(code, "POST", "/payments", body)
    for body in (payment(flat, 0), payment(flat, -5), payment(flat, 10**12)):
        assert (await office.call("POST", "/payments", body)).status_code == 422
    assert (await office.call("POST", "/payments", payment(other.a101, 5))).status_code == 404


async def test_late_fee_is_charged_once(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    await office.ok("PUT", "/settings", {"late_fee_paise": 5000})
    await office.charge("Maintenance", "per_flat", 100000)
    opening = {"amount_paise": 70000, "due_on": str(TODAY - timedelta(days=90))}
    await office.ok("POST", f"/flats/{world.b201}/opening-balance", opening)
    await office.refused("opening_exists", "POST", f"/flats/{world.b201}/opening-balance", opening)
    await office.publish()
    await office.pay(world.a101, 100000)
    await make_overdue(db)
    rows = {r["flat"]: r for r in (await office.ok("GET", "/dues"))["rows"]}
    assert rows["A-101"]["overdue_since"] is None and rows["A-102"]["overdue_since"]

    await office.publish(NEXT_MONTH)
    totals = {
        flat: (await office.flat(flat))["bills"][0]["total_paise"]
        for flat in (world.a101, world.a102, world.b201)
    }
    # Old notebook dues carry no fee, only the unpaid monthly bill does.
    assert totals == {world.a101: 100000, world.a102: 105000, world.b201: 105000}

    # The first bill is still unpaid, but its fee was already charged. The second is overdue now.
    await make_overdue(db)
    third = (NEXT_MONTH + timedelta(days=32)).replace(day=1)
    await office.publish(third, DUE + timedelta(days=1))
    lines = (await office.flat(world.a102))["bills"][0]["lines"]
    assert [line["kind"] for line in lines] == ["charge", "late_fee"]


async def test_nothing_to_bill_and_bad_dates(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    parking = await office.charge("Parking", "chosen_flats", 50000)
    body = await office.run_body()
    await office.refused(
        "charge_not_found", "POST", "/months/preview", {**body, "charge_ids": [str(uuid4())]}
    )
    assert body["charge_ids"] == [parking]
    await office.refused("nothing_to_bill", "POST", "/months", {**body, "expected_total_paise": 0})
    for code, extra in (
        ("invalid_month", {"month": str(MONTH + timedelta(days=1))}),
        ("invalid_month", {"month": "2020-01-01"}),
        ("invalid_due_date", {"due_on": str(TODAY - timedelta(days=2))}),
    ):
        await office.refused(code, "POST", "/months/preview", {**body, **extra})
    assert (await db.scalars(select(BillRun))).all() == []


async def test_expenses(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    body = {
        "id": str(uuid4()),
        "spent_on": str(TODAY),
        "category": "Lift",
        "payee": "Otis",
        "amount_paise": 500000,
    }
    for _ in range(2):
        await office.ok("POST", "/expenses", body)
    second = {**body, "id": str(uuid4()), "amount_paise": 100}
    await office.ok("POST", "/expenses", second)
    await office.ok("POST", f"/expenses/{second['id']}/cancel", {"reason": "Typed twice"})
    query = f"/expenses?start={TODAY}&end={TODAY}"
    listed = await office.ok("GET", query)
    assert (listed["total_paise"], len(listed["items"])) == (500000, 2)
    assert (await office.call("GET", query, who=office.world.owner)).status_code == 403
    await office.refused("invalid_range", "GET", f"/expenses?start={TODAY}&end=2020-01-01")


async def test_spreadsheets(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    await office.charge("Maintenance", "per_flat", 100050)
    await office.publish()
    await office.pay(world.a101, 50, method="upi", reference="=1+1")
    dues = await office.call("GET", "/dues/export")
    rows = list(csv.reader(io.StringIO(dues.content.decode("utf-8-sig"))))
    assert rows[1] == ["A-101", "1000.50", "0.50", "1000.00", "0.00", ""]
    paid = await office.call("GET", f"/payments/export?start={TODAY}&end={TODAY}")
    rows = list(csv.reader(io.StringIO(paid.content.decode("utf-8-sig"))))
    assert rows[1][4] == "'=1+1"  # never a live formula


@pytest.mark.parametrize(
    "statement",
    [
        "UPDATE colony.bills SET total_paise = 1",
        "DELETE FROM colony.bills",
        "UPDATE colony.bill_lines SET label = 'x'",
        "DELETE FROM colony.payments",
        "UPDATE colony.payments SET amount_paise = 1",
        "UPDATE colony.payments SET reversed_at = NULL, reversal_reason = NULL",
    ],
)
async def test_the_database_keeps_the_books(
    client: AsyncClient, db: AsyncSession, statement: str
) -> None:
    office = await make_office(client, db)
    await office.charge("Maintenance", "per_flat", 100000)
    await office.publish()
    paid = await office.pay(office.world.a101, 100)
    await office.ok("POST", f"/payments/{paid['id']}/reverse", {"reason": "Wrong"})
    with pytest.raises(DBAPIError, match="cannot be changed"):
        await db.execute(text(statement))


async def test_the_database_refuses_a_line_that_breaks_the_total(
    client: AsyncClient, db: AsyncSession
) -> None:
    office = await make_office(client, db)
    await office.charge("Maintenance", "per_flat", 100000)
    await office.publish()
    bill = (await db.scalars(select(Bill))).first()
    assert bill is not None
    db.add(
        BillLine(
            society_id=bill.society_id,
            bill_id=bill.id,
            kind="charge",
            label="Extra",
            quantity=1,
            rate_paise=5,
            amount_paise=5,
        )
    )
    with pytest.raises(DBAPIError, match="does not match its lines"):
        await db.commit()
