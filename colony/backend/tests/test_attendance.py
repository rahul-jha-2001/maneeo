from datetime import date, datetime, time, timedelta
from typing import Any
from uuid import UUID
from zoneinfo import ZoneInfo

from httpx import AsyncClient, Response
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import SocietyRole
from src.shared.models import AuditEvent
from tests.world import Person, World, make_world

IST = ZoneInfo("Asia/Kolkata")
TODAY = datetime.now(IST).date()
DAY = TODAY - timedelta(days=2)


def at(day: date, hour: int, minute: int = 0) -> str:
    return datetime.combine(day, time(hour, minute), IST).isoformat()


async def call(
    client: AsyncClient,
    world: World,
    method: str,
    path: str = "",
    body: Any = None,
    who: Person | None = None,
) -> Response:
    headers = (who or world.admin).headers
    url = f"{world.url}/attendance{path}"
    return await client.request(method, url, json=body, headers=headers)


async def mark(
    client: AsyncClient,
    world: World,
    role_id: UUID,
    body: Any,
    day: date = DAY,
    who: Person | None = None,
) -> Response:
    return await call(client, world, "PUT", f"/{role_id}/{day}", body, who)


async def test_a_day_across_midnight_and_the_month(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    night = {"came_at": at(DAY, 22), "left_at": at(DAY + timedelta(days=1), 6, 30)}
    saved = await mark(client, world, world.guard_role_id, night, who=world.manager)
    assert saved.status_code == 200, saved.text
    assert saved.json()["marked_by"] == {"id": str(world.manager.user_id), "name": "Mohan Manager"}
    # Just after midnight here is still the day before in UTC.
    early = {"came_at": at(DAY, 0, 15)}
    assert (await mark(client, world, world.worker.link_id, early)).status_code == 200

    rows = (await call(client, world, "GET", f"?day={DAY}")).json()
    by_role = {r["role_id"]: r for r in rows}
    guard = by_role[str(world.guard_role_id)]
    assert datetime.fromisoformat(guard["left_at"]) == datetime.fromisoformat(night["left_at"])
    assert by_role[str(world.admin.link_id)]["came_at"] is None and len(rows) == 5

    # Saving again changes the same row, and a note alone keeps it.
    changed = await mark(client, world, world.guard_role_id, {"note": "On leave"})
    assert (changed.json()["came_at"], changed.json()["note"]) == (None, "On leave")
    await mark(client, world, world.guard_role_id, night)

    month = f"?month={DAY:%Y-%m}"
    totals = {r["role_id"]: r for r in (await call(client, world, "GET", f"/month{month}")).json()}
    assert (totals[str(world.guard_role_id)]["days_came"], 510) == (
        1,
        totals[str(world.guard_role_id)]["minutes"],
    )
    worker = totals[str(world.worker.link_id)]
    assert (worker["days_came"], worker["minutes"]) == (1, 0)

    assert (await mark(client, world, world.guard_role_id, {})).json()["marked_by"] is None
    rows = (await call(client, world, "GET", f"?day={DAY}")).json()
    assert next(r for r in rows if r["role_id"] == str(world.guard_role_id))["came_at"] is None
    actions = set(await db.scalars(select(AuditEvent.action)))
    assert {"attendance.saved", "attendance.removed"} <= actions


async def test_what_cannot_be_saved(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    worker = world.worker.link_id
    now = datetime.now(IST)
    for code, body, day in (
        ("came_at_required", {"left_at": at(DAY, 10)}, DAY),
        ("wrong_day", {"came_at": at(DAY + timedelta(days=1), 9)}, DAY),
        ("invalid_left_at", {"came_at": at(DAY, 9), "left_at": at(DAY, 8)}, DAY),
        (
            "invalid_left_at",
            {"came_at": at(DAY, 9), "left_at": at(DAY + timedelta(days=1), 10)},
            DAY,
        ),
        (
            "future_time",
            {"came_at": now.isoformat(), "left_at": (now + timedelta(hours=1)).isoformat()},
            now.date(),
        ),
        ("future_date", {"note": "Leave"}, TODAY + timedelta(days=1)),
        ("not_working_then", {"note": "Leave"}, date(2025, 12, 31)),
    ):
        response = await mark(client, world, worker, body, day)
        assert response.json()["error"]["code"] == code, (code, response.text)
    naive = {"came_at": f"{DAY}T09:00:00"}
    assert (await mark(client, world, worker, naive)).status_code == 422
    ahead = await call(client, world, "GET", f"?day={TODAY + timedelta(days=1)}")
    assert ahead.json()["error"]["code"] == "future_date"
    assert (await call(client, world, "GET", "/month?month=2026-13")).status_code == 422

    # A job that is over can still be filled in for the days it lasted.
    await db.execute(
        update(SocietyRole).where(SocietyRole.id == worker).values(status="ended", ends_on=DAY)
    )
    await db.commit()
    assert (await mark(client, world, worker, {"came_at": at(DAY, 9)})).status_code == 200
    after = await mark(client, world, worker, {"note": "x"}, DAY + timedelta(days=1))
    assert after.json()["error"]["code"] == "not_working_then"
    today = (await call(client, world, "GET")).json()
    assert str(worker) not in {r["role_id"] for r in today}


async def test_who_may_mark_and_see(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    other = await make_world(db, "91111111")
    worker = world.worker.link_id
    came = {"came_at": at(DAY, 9)}
    for who in (world.worker, world.secretary, world.owner):
        assert (await call(client, world, "GET", who=who)).status_code == 403
        assert (await call(client, world, "GET", "/month", who=who)).status_code == 403
        assert (await mark(client, world, worker, came, who=who)).status_code == 403
    own = await mark(client, world, world.manager.link_id, came, who=world.manager)
    assert own.json()["error"]["code"] == "own_attendance"
    assert (await mark(client, world, world.admin.link_id, came)).status_code == 200
    assert (await mark(client, world, other.worker.link_id, came)).status_code == 404
    assert (await mark(client, other, worker, came)).status_code == 404

    now = {"came_at": datetime.now(IST).isoformat()}
    assert (await mark(client, world, worker, now, TODAY)).status_code == 200

    async def person(user_id: UUID, who: Person) -> Any:
        url = f"{world.url}/people/{user_id}"
        return (await client.get(url, headers=who.headers)).json()["attendance"]

    mine = {"month": f"{TODAY:%Y-%m}", "days_came": 1}
    for who in (world.worker, world.manager, world.admin):
        assert await person(world.worker.user_id, who) == mine
    for who in (world.secretary, world.owner):
        assert await person(world.worker.user_id, who) is None
    assert await person(world.owner.user_id, world.admin) is None
    await db.execute(
        update(SocietyRole).where(SocietyRole.id == worker).values(status="ended", ends_on=TODAY)
    )
    await db.commit()
    assert await person(world.worker.user_id, world.admin) is None
