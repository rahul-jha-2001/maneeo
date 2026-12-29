import asyncio
from datetime import date, timedelta
from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateEvent
from src.identity.models import User
from src.notifications.models import Notification
from src.properties.models import FlatUser
from src.shared.models import utc_now
from tests.test_gate_support import ago, at_time, login_guard, make_gate
from tests.world import Person, World, make_world


async def add_resident(db: AsyncSession, world: World, flat: UUID, **extra: Any) -> Person:
    number = f"+9170000{uuid4().int % 100000:05d}"
    user = User(id=uuid4(), firebase_uid=number[1:], phone=number, display_name="Fiza Family")
    db.add(user)
    await db.flush()
    values: dict[str, Any] = {
        "relation": "family",
        "lives_here": True,
        "approves_visitors": True,
        "sees_bills": False,
        "pays_bills": False,
        "starts_on": date(2026, 1, 1),
        **extra,
    }
    row = FlatUser(
        society_id=world.society_id,
        flat_id=flat,
        user_id=user.id,
        **values,
    )
    db.add(row)
    await db.commit()
    return Person(user.id, number, row.id)


def decision(flat: UUID, answer: str = "approved") -> dict[str, str]:
    return {"flat_id": str(flat), "decision": answer}


async def test_two_residents_answering_together_leave_one_answer(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    family = await add_resident(db, world, world.a101)
    for _ in range(5):
        visit = await guard.arrive(world.a101)
        url = f"{world.url}/visits/{visit}/decision"
        one, two = await asyncio.gather(
            client.post(url, json=decision(world.a101, "approved"), headers=world.owner.headers),
            client.post(url, json=decision(world.a101, "refused"), headers=family.headers),
        )
        assert sorted([one.status_code, two.status_code]) == [200, 409], one.text + two.text
        winner, loser = (one, two) if one.status_code == 200 else (two, one)
        kept = winner.json()["flats"][0]
        error = loser.json()["error"]
        assert error["code"] == "already_answered"
        assert error["details"] == {
            "decided_by": kept["decided_by"],
            "decision": kept["decision"],
        }
        events = list(
            await db.scalars(
                select(GateEvent.kind).where(
                    GateEvent.visit_id == UUID(visit), GateEvent.kind != "arrived"
                )
            )
        )
        assert events == [kept["decision"]]


async def test_repeating_your_own_answer_is_fine_even_after_expiry_or_leaving(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    t0 = utc_now() - timedelta(minutes=10)
    visit = await guard.arrive(world.a101, at=t0.isoformat())
    url = f"{world.url}/visits/{visit}/decision"
    body = decision(world.a101)
    first, second = await asyncio.gather(
        at_time(t0, lambda: client.post(url, json=body, headers=world.owner.headers)),
        at_time(t0, lambda: client.post(url, json=body, headers=world.owner.headers)),
    )
    assert first.status_code == second.status_code == 200
    assert first.json()["status"] == "approved"
    assert first.json()["flats"][0]["decided_via"] == "app"

    # Repeating after 5 minutes still succeeds; changing answer still fails.
    repeat_late = await client.post(url, json=body, headers=world.owner.headers)
    assert repeat_late.status_code == 200
    changed = await client.post(
        url, json=decision(world.a101, "refused"), headers=world.owner.headers
    )
    assert changed.status_code == 409

    # Repeating after enter + leave still succeeds.
    assert (await guard.enter(visit)).status_code == 200
    assert (await guard.leave(visit)).status_code == 200
    repeat_after_left = await client.post(url, json=body, headers=world.owner.headers)
    assert repeat_after_left.status_code == 200


async def test_late_app_answer_on_approved_visit_and_after_leaving(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    t0 = utc_now() - timedelta(minutes=10)
    visit = await guard.arrive(world.a101, world.b201, at=t0.isoformat())
    url = f"{world.url}/visits/{visit}/decision"

    # Owner approves within 5 minutes -> visit becomes approved.
    ok = await at_time(
        t0 + timedelta(minutes=1),
        lambda: client.post(url, json=decision(world.a101), headers=world.owner.headers),
    )
    assert ok.status_code == 200 and ok.json()["status"] == "approved"

    # After 5 minutes, neighbour's unanswered flat shows no_response and app decision is expired.
    seen = await client.get(f"{world.url}/visits/{visit}", headers=world.neighbour.headers)
    assert seen.json()["status"] == "approved"
    assert seen.json()["flats"][0]["decision"] == "no_response"
    late = await client.post(url, json=decision(world.b201), headers=world.neighbour.headers)
    assert late.status_code == 409 and late.json()["error"]["code"] == "request_expired"

    # Once visitor leaves, unanswered flat (even within 5 min on a fresh visit) gets visit_ended.
    fresh = await guard.arrive(world.a101, world.b201)
    fresh_url = f"{world.url}/visits/{fresh}/decision"
    assert (
        await client.post(fresh_url, json=decision(world.a101), headers=world.owner.headers)
    ).status_code == 200
    assert (await guard.enter(fresh)).status_code == 200
    assert (await guard.leave(fresh)).status_code == 200
    after_left = await client.post(
        fresh_url, json=decision(world.b201), headers=world.neighbour.headers
    )
    assert after_left.status_code == 409 and after_left.json()["error"]["code"] == "visit_ended"


async def test_only_an_approver_of_that_flat_decides(client: AsyncClient, db: AsyncSession) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    visit = await guard.arrive(world.a102)
    url = f"{world.url}/visits/{visit}/decision"
    for person in (world.landlord, world.neighbour, world.admin, world.worker):
        response = await client.post(url, json=decision(world.a102), headers=person.headers)
        assert response.status_code == 403, response.text
    for stranger_url in (url, f"{other.url}/visits/{visit}/decision"):
        response = await client.post(
            stranger_url, json=decision(world.a102), headers=other.tenant.headers
        )
        assert response.status_code == 404
    foreign = await client.post(url, json=decision(other.a102), headers=world.tenant.headers)
    assert foreign.status_code == 403
    not_visited = await client.post(url, json=decision(world.a101), headers=world.owner.headers)
    assert not_visited.status_code == 404


async def test_residents_see_only_their_flats_since_they_moved_in(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    old = await guard.arrive(world.a101, at=ago(days=10))
    shared = await guard.arrive(world.a101, world.b201)
    mine = (await client.get(f"{world.url}/visits", headers=world.owner.headers)).json()
    assert [v["id"] for v in mine["items"]] == [shared, old]
    assert [f["label"] for f in mine["items"][0]["flats"]] == ["A-101"]
    page = await client.get(f"{world.url}/visits?limit=1", headers=world.owner.headers)
    assert page.json()["next_before"] is not None
    rest = await client.get(
        f"{world.url}/visits",
        params={"limit": 1, "before": page.json()["next_before"]},
        headers=world.owner.headers,
    )
    assert [v["id"] for v in rest.json()["items"]] == [old]
    assert rest.json()["next_before"] is None

    newcomer = await add_resident(
        db, world, world.a101, starts_on=(utc_now() - timedelta(days=2)).date()
    )
    seen = (await client.get(f"{world.url}/visits", headers=newcomer.headers)).json()
    assert [v["id"] for v in seen["items"]] == [shared]
    hidden = await client.get(f"{world.url}/visits/{old}", headers=newcomer.headers)
    assert hidden.status_code == 404
    answer = await client.post(
        f"{world.url}/visits/{old}/decision",
        json=decision(world.a101),
        headers=newcomer.headers,
    )
    assert answer.status_code == 404


async def test_moving_out_ends_access(client: AsyncClient, db: AsyncSession) -> None:
    world, guard = await make_gate(client, db)
    visit = await guard.arrive(world.a102)
    await db.execute(
        update(FlatUser)
        .where(FlatUser.id == world.tenant.link_id)
        .values(status="ended", ends_on=date(2026, 12, 26))
    )
    await db.commit()
    headers = world.tenant.headers
    for response in (
        await client.get(f"{world.url}/visits", headers=headers),
        await client.get(f"{world.url}/visits/{visit}", headers=headers),
        await client.post(
            f"{world.url}/visits/{visit}/decision", json=decision(world.a102), headers=headers
        ),
        await client.get(f"{world.url}/passes", headers=headers),
        await client.get(f"{world.url}/daily-help", headers=headers),
    ):
        assert response.status_code == 404, response.text


async def test_check_after_phone_approval_and_dispute_reaches_the_office(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    family = await add_resident(db, world, world.a101)
    visit = await guard.arrive(world.a101)
    url = f"{world.url}/visits/{visit}/check"
    body = {"flat_id": str(world.a101), "check": "disputed"}
    early = await client.post(url, json=body, headers=world.owner.headers)
    assert early.status_code == 409 and early.json()["error"]["code"] == "not_phone_approval"
    assert (await guard.phone_answer(visit, world.a101, "approved")).status_code == 200
    assert (await client.post(url, json=body, headers=world.neighbour.headers)).status_code == 404
    assert (await client.post(url, json=body, headers=world.admin.headers)).status_code == 404
    one, two = await asyncio.gather(
        client.post(url, json=body, headers=world.owner.headers),
        client.post(url, json=body, headers=family.headers),
    )
    assert one.status_code == two.status_code == 200
    assert one.json()["flats"][0]["resident_check"] == "disputed"
    notes = list(
        await db.scalars(select(Notification).where(Notification.kind == "visit_disputed"))
    )
    assert {n.user_id for n in notes} == {world.admin.user_id, world.manager.user_id}
    assert len(notes) == 2
    undo = await client.post(url, json=body | {"check": "confirmed"}, headers=family.headers)
    assert undo.status_code == 409


async def test_a_landlord_cannot_check_a_flat_they_do_not_live_in(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    visit = await guard.arrive(world.a102)
    assert (await guard.phone_answer(visit, world.a102, "approved")).status_code == 200
    response = await client.post(
        f"{world.url}/visits/{visit}/check",
        json={"flat_id": str(world.a102), "check": "confirmed"},
        headers=world.landlord.headers,
    )
    assert response.status_code == 403


async def test_a_guard_sees_what_their_own_shift_recorded(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)

    async def entries(shift_id: str) -> Any:
        url = f"{guard.url}/shifts/{shift_id}/visits"
        return (await client.get(url, headers=guard.headers)).json()

    first_shift = guard.shift_id
    inside = await guard.arrive(world.a101)
    turned_away = await guard.arrive(world.a101)
    assert (await guard.phone_answer(inside, world.a101, "approved")).status_code == 200
    assert (await guard.enter(inside)).status_code == 200
    assert (await guard.turn_away(turned_away)).status_code == 200
    assert [v["id"] for v in await entries(first_shift)] == [turned_away, inside]

    await guard.start_shift()
    assert (await entries(first_shift))["error"]["code"] == "shift_not_found"
    assert await entries(guard.shift_id) == []
    assert (await guard.leave(inside)).status_code == 200
    assert [v["id"] for v in await entries(guard.shift_id)] == [inside]

    mgr = await login_guard(client, world, world.manager)
    url = f"{guard.url}/shifts/{guard.shift_id}/visits"
    assert (await client.get(url, headers=mgr.headers)).status_code == 404
