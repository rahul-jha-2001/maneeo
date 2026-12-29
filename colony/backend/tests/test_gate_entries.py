import asyncio
from datetime import timedelta
from uuid import UUID, uuid4

from httpx import AsyncClient
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.files.models import StoredFile
from src.gate.models import GateEvent, GateVisit
from src.gate.retention import purge_old_visits
from src.identity.models import User
from src.notifications.models import Notification
from src.shared.models import Job, utc_now
from tests.test_gate_support import ago, at_time, login_guard, make_gate, parse
from tests.world import make_world


async def _notes(db: AsyncSession, kind: str) -> list[Notification]:
    return list(await db.scalars(select(Notification).where(Notification.kind == kind)))


async def test_arrival_requires_photo_and_rejects_stolen_or_reused_photo(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    other_guard = await login_guard(client, other, other.guard)

    # Missing photo on normal guest and even with a pass -> 422 photo_required.
    no_photo = await guard.post_visit(world.a101, photo=False)
    assert no_photo.status_code == 422 and no_photo.json()["error"]["code"] == "photo_required"

    # Photo uploaded by someone else (or in another society) -> 422 invalid_file.
    other_society_photo = await other_guard.upload_photo()
    assert (await guard.post_visit(world.a101, photo_id=other_society_photo)).json()["error"][
        "code"
    ] == "invalid_file"

    mgr_guard = await login_guard(client, world, world.manager)
    mgr_photo = await mgr_guard.upload_photo()
    assert (await guard.post_visit(world.a101, photo_id=mgr_photo)).json()["error"][
        "code"
    ] == "invalid_file"

    # Reused photo (concurrently and sequentially) -> only one succeeds.
    photo_id = await guard.upload_photo()
    one, two = await asyncio.gather(
        guard.post_visit(world.a101, photo_id=photo_id),
        guard.post_visit(world.a101, photo_id=photo_id),
    )
    assert sorted([one.status_code, two.status_code]) == [201, 422]
    loser = one if one.status_code == 422 else two
    assert loser.json()["error"]["code"] == "invalid_file"

    again = await guard.post_visit(world.a101, photo_id=photo_id)
    assert again.status_code == 422 and again.json()["error"]["code"] == "invalid_file"


async def test_same_visit_id_is_idempotent_for_same_person_and_taken_for_others(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    other_guard = await login_guard(client, other, other.guard)
    mgr_guard = await login_guard(client, world, world.manager)

    visit_id = str(uuid4())
    photo_id = await guard.upload_photo()
    one, two = await asyncio.gather(
        guard.post_visit(world.a101, visit_id=visit_id, photo_id=photo_id),
        guard.post_visit(world.a101, visit_id=visit_id, photo_id=photo_id),
    )
    assert one.status_code == two.status_code == 201
    assert one.json()["id"] == two.json()["id"] == visit_id
    assert await db.scalar(select(func.count()).select_from(GateVisit)) == 1

    # Different person in same society or another society -> 409 id_taken.
    for stranger in (mgr_guard, other_guard):
        res = await stranger.post_visit(
            other.a101 if stranger is other_guard else world.a101, visit_id=visit_id
        )
        assert res.status_code == 409 and res.json()["error"]["code"] == "id_taken"

    # Foreign flat -> 404 flat_not_found.
    foreign = await guard.post_visit(other.a101)
    assert foreign.status_code == 404 and foreign.json()["error"]["code"] == "flat_not_found"


async def test_arrival_waits_and_alerts_only_approvers(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    visit_id = await guard.arrive(world.a102, vehicle_number="mh 12-ab 1234")
    (visit,) = await guard.visits()
    assert visit["status"] == "waiting" and visit["vehicle_number"] == "MH12AB1234"
    assert visit["gate_name"] == "Main Gate"
    assert parse(visit["expires_at"]) == parse(visit["asked_at"]) + timedelta(minutes=5)
    assert parse(visit["call_from"]) == parse(visit["arrived_at"]) + timedelta(seconds=60)
    (note,) = await _notes(db, "visitor_waiting")
    assert note.user_id == world.tenant.user_id
    assert note.link == {"screen": "visit", "society_id": str(world.society_id), "id": visit_id}
    jobs = list(await db.scalars(select(Job)))
    assert [job.payload["urgent"] for job in jobs] == [True]


async def test_five_minute_expiry_ask_again_and_concurrency(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    t0 = utc_now() - timedelta(minutes=10)

    # Approval at 4:59 succeeds; at 5:01 it is expired.
    v1 = await guard.arrive(world.a101, at=t0.isoformat())
    ok = await at_time(
        t0 + timedelta(minutes=4, seconds=59),
        lambda: client.post(
            f"{world.url}/visits/{v1}/decision",
            json={"flat_id": str(world.a101), "decision": "approved"},
            headers=world.owner.headers,
        ),
    )
    assert ok.status_code == 200 and ok.json()["status"] == "approved"
    assert ok.json()["call_from"] is None

    v2 = await guard.arrive(world.a101, at=t0.isoformat())
    t_exp = t0 + timedelta(minutes=5, seconds=1)
    listed = await guard.visits(at=t_exp.isoformat())
    by_id = {v["id"]: v for v in listed}
    assert by_id[v2]["status"] == "expired"
    assert by_id[v2]["flats"][0]["decision"] == "no_response"
    assert by_id[v2]["call_from"] is not None

    late = await at_time(
        t_exp,
        lambda: client.post(
            f"{world.url}/visits/{v2}/decision",
            json={"flat_id": str(world.a101), "decision": "approved"},
            headers=world.owner.headers,
        ),
    )
    assert late.status_code == 409 and late.json()["error"]["code"] == "request_expired"

    # Asking again while still in 5 minutes changes nothing.
    t_early = t0 + timedelta(minutes=2)
    noop = await guard.ask_again(v2, at=t_early.isoformat())
    assert noop.status_code == 200 and parse(noop.json()["asked_at"]) == t0

    # Asking again twice at once when expired sends ONE message and ONE event.
    before_notes = len(await _notes(db, "visitor_waiting"))
    r1, r2 = await asyncio.gather(
        guard.ask_again(v2, at=t_exp.isoformat()),
        guard.ask_again(v2, at=t_exp.isoformat()),
    )
    assert r1.status_code == r2.status_code == 200
    assert r1.json()["status"] == "waiting"
    assert parse(r1.json()["asked_at"]) == t_exp
    assert len(await _notes(db, "visitor_waiting")) == before_notes + 1
    asked_events = list(
        await db.scalars(
            select(GateEvent).where(GateEvent.visit_id == UUID(v2), GateEvent.kind == "asked_again")
        )
    )
    assert len(asked_events) == 1

    # Now owner can approve within the new 5 minutes.
    approved = await at_time(
        t_exp + timedelta(minutes=2),
        lambda: client.post(
            f"{world.url}/visits/{v2}/decision",
            json={"flat_id": str(world.a101), "decision": "approved"},
            headers=world.owner.headers,
        ),
    )
    assert approved.status_code == 200 and approved.json()["status"] == "approved"


async def test_ask_again_asks_only_unanswered_flats_when_one_refused(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    t0 = utc_now() - timedelta(minutes=10)
    visit_id = await guard.arrive(world.a101, world.b201, at=t0.isoformat())
    refused = await at_time(
        t0 + timedelta(minutes=1),
        lambda: client.post(
            f"{world.url}/visits/{visit_id}/decision",
            json={"flat_id": str(world.a101), "decision": "refused"},
            headers=world.owner.headers,
        ),
    )
    assert refused.status_code == 200 and refused.json()["status"] == "waiting"

    before_notes = [n.user_id for n in await _notes(db, "visitor_waiting")]
    assert sorted(before_notes) == sorted([world.owner.user_id, world.neighbour.user_id])

    asked = await guard.ask_again(visit_id, at=(t0 + timedelta(minutes=6)).isoformat())
    assert asked.status_code == 200
    flats = {f["label"]: f for f in asked.json()["flats"]}
    assert flats["A-101"]["decision"] == "refused"
    assert flats["B-201"]["decision"] == "pending"

    after_notes = [n.user_id for n in await _notes(db, "visitor_waiting")]
    assert after_notes.count(world.owner.user_id) == 1
    assert after_notes.count(world.neighbour.user_id) == 2


async def test_phone_answer_after_expiry_and_no_app_flat(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    t0 = utc_now() - timedelta(minutes=10)
    v = await guard.arrive(world.a101, at=t0.isoformat())
    # Too early (at +30s) -> ask_app_first.
    early = await guard.phone_answer(
        v, world.a101, "approved", at=(t0 + timedelta(seconds=30)).isoformat()
    )
    assert early.status_code == 409 and early.json()["error"]["code"] == "ask_app_first"

    # After 5 min expiry, phone answer still works and sends visitor_check.
    ans = await guard.phone_answer(
        v, world.a101, "approved", at=(t0 + timedelta(minutes=7)).isoformat()
    )
    assert ans.status_code == 200 and ans.json()["status"] == "approved"
    (note,) = await _notes(db, "visitor_check")
    assert note.user_id == world.owner.user_id and "Was this your visitor" in note.body

    # Flat without app can be phoned immediately.
    await db.execute(update(User).where(User.id == world.owner.user_id).values(firebase_uid=None))
    await db.commit()
    v2 = await guard.arrive(world.a101)
    immediate = await guard.phone_answer(v2, world.a101, "approved", at=ago())
    assert immediate.status_code == 200


async def test_turn_away_from_each_state_and_repeats_leave_one_event(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    t0 = utc_now() - timedelta(minutes=10)

    # 1. From waiting.
    v_wait = await guard.arrive(world.a101)
    assert (await guard.enter(v_wait)).status_code == 409  # cannot enter without approval
    assert (await guard.turn_away(v_wait)).json()["status"] == "turned_away"
    # Approving afterwards -> 409 visit_ended (app) / 409 not_allowed_now (phone) / enter -> 409.
    late_app = await client.post(
        f"{world.url}/visits/{v_wait}/decision",
        json={"flat_id": str(world.a101), "decision": "approved"},
        headers=world.owner.headers,
    )
    assert late_app.status_code == 409 and late_app.json()["error"]["code"] == "visit_ended"
    assert (await guard.phone_answer(v_wait, world.a101, "approved")).status_code == 409
    assert (await guard.enter(v_wait)).status_code == 409

    # 2. From expired.
    v_exp = await guard.arrive(world.a101, at=t0.isoformat())
    turned_exp = await guard.turn_away(v_exp, at=(t0 + timedelta(minutes=6)).isoformat())
    assert turned_exp.status_code == 200 and turned_exp.json()["status"] == "turned_away"

    # 3. From approved, and repeating turn-away leaves one event.
    v_app = await guard.arrive(world.a101)
    await guard.phone_answer(v_app, world.a101, "approved")
    t1, t2 = await asyncio.gather(guard.turn_away(v_app), guard.turn_away(v_app))
    assert t1.status_code == t2.status_code == 200
    assert (
        await db.scalar(
            select(func.count())
            .select_from(GateEvent)
            .where(GateEvent.visit_id == UUID(v_app), GateEvent.kind == "turned_away")
        )
    ) == 1

    # 4. enter / leave / phone-answer repeats leave one event, and cannot turn away inside/left.
    v_in = await guard.arrive(world.a101)
    p1, p2 = await asyncio.gather(
        guard.phone_answer(v_in, world.a101, "approved"),
        guard.phone_answer(v_in, world.a101, "approved"),
    )
    assert p1.status_code == p2.status_code == 200
    e1, e2 = await asyncio.gather(guard.enter(v_in), guard.enter(v_in))
    assert e1.status_code == e2.status_code == 200 and e1.json()["status"] == "inside"
    assert (await guard.turn_away(v_in)).status_code == 409
    l1, l2 = await asyncio.gather(guard.leave(v_in), guard.leave(v_in))
    assert l1.status_code == l2.status_code == 200 and l1.json()["status"] == "left"
    assert (await guard.turn_away(v_in)).status_code == 409
    for kind in ("approved", "entered", "left"):
        count = await db.scalar(
            select(func.count())
            .select_from(GateEvent)
            .where(GateEvent.visit_id == UUID(v_in), GateEvent.kind == kind)
        )
        assert count == 1, kind


async def test_visit_list_windows_drop_old_expired_and_finished(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    old_expired = await guard.arrive(world.a101, at=ago(minutes=66))
    recent_expired = await guard.arrive(world.a101, at=ago(minutes=64))
    old_left = await guard.arrive(world.a101, at=ago(hours=3))
    await guard.phone_answer(old_left, world.a101, "approved", at=ago(hours=2, minutes=50))
    await guard.enter(old_left, at=ago(hours=2, minutes=45))
    await guard.leave(old_left, at=ago(minutes=65))
    old_turned = await guard.arrive(world.a101, at=ago(hours=2))
    await guard.turn_away(old_turned, at=ago(minutes=65))
    fresh_turned = await guard.arrive(world.a101, at=ago(minutes=30))
    await guard.turn_away(fresh_turned, at=ago(minutes=20))

    ids = [v["id"] for v in await guard.visits()]
    assert old_expired not in ids and old_left not in ids and old_turned not in ids
    assert set(ids) == {recent_expired, fresh_turned}


async def test_retention_deletes_orphan_visitor_photos_older_than_24_hours(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    attached_id = await guard.upload_photo()
    await guard.arrive(world.a101, photo_id=attached_id, at=ago(days=2))
    old_orphan = await guard.upload_photo()
    fresh_orphan = await guard.upload_photo()

    await db.execute(
        update(StoredFile)
        .where(StoredFile.id.in_([UUID(attached_id), UUID(old_orphan)]))
        .values(created_at=utc_now() - timedelta(hours=25))
    )
    await db.commit()

    await purge_old_visits(db)
    rows = {
        row.id: row.deleted_at
        for row in await db.scalars(
            select(StoredFile).where(
                StoredFile.id.in_([UUID(attached_id), UUID(old_orphan), UUID(fresh_orphan)])
            )
        )
    }
    assert rows[UUID(old_orphan)] is not None
    assert rows[UUID(attached_id)] is None
    assert rows[UUID(fresh_orphan)] is None
