import asyncio
from typing import Any
from uuid import uuid4

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateEvent, GateVisit, GateVisitFlat
from src.notifications.models import Notification
from src.shared.models import AuditEvent, Job
from tests.test_gate_support import ago, make_gate, new_phone
from tests.world import make_world


async def _count(db: AsyncSession, model: Any) -> int:
    return await db.scalar(select(func.count()).select_from(model)) or 0


async def _notes(db: AsyncSession, kind: str) -> list[Notification]:
    return list(await db.scalars(select(Notification).where(Notification.kind == kind)))


async def test_a_night_uploaded_twice_at_once_is_saved_once(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    events: list[dict[str, Any]] = []
    for _ in range(12):
        arrival = phone.arrival(world.a101, offline=True, at=ago(hours=3))
        visit = str(arrival["visit_id"])
        events += [
            arrival,
            phone.event("approved", visit, flat_id=str(world.a101), decided_via="phone_call"),
            phone.event("entered", visit),
            phone.event("left", visit),
        ]
    first, second = await asyncio.gather(phone.sync(*events), phone.sync(*events))
    for one, two in zip(first, second, strict=True):
        assert sorted([one["status"], two["status"]]) == ["already_saved", "saved"]
    assert await _count(db, GateVisit) == 12
    assert await _count(db, GateVisitFlat) == 12
    assert await _count(db, GateEvent) == 48
    assert len(await _notes(db, "visitor_check")) == 12
    third = await phone.sync(*events)
    assert {r["status"] for r in third} == {"already_saved"}


async def test_one_bad_event_does_not_block_the_rest(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    second_phone = await new_phone(client, world)
    await second_phone.start_shift(world.guard_membership_id)
    first = phone.arrival(world.a101)
    visit = str(first["visit_id"])
    await phone.save(first)

    reused = phone.arrival(world.a101)
    reused["device_seq"] = first["device_seq"]
    foreign_shift = phone.arrival(world.a101)
    foreign_shift["shift_id"] = second_phone.shift_id
    cases = [
        (reused, "sequence_reused"),
        (foreign_shift, "unknown_shift"),
        (phone.event("left", str(uuid4())), "unknown_visit"),
        (phone.arrival(other.a101), "unknown_flat"),
        (phone.event("arrived", str(uuid4())), "missing_field"),
        (phone.event("approved", visit, flat_id=str(world.a101)), "missing_field"),
        (phone.event("refused", visit, decided_via="phone_call"), "missing_field"),
        (phone.event("no_response", visit), "missing_field"),
        (phone.event("no_response", visit, flat_id=str(world.b201)), "unknown_flat"),
        (phone.event("entered", visit), "not_allowed_now"),
        (phone.event("left", visit), "not_allowed_now"),
        (phone.arrival(world.a101, visit_id=visit), "not_allowed_now"),
        (phone.arrival(world.a101, pass_id=str(uuid4())), "invalid_pass"),
        (phone.arrival(world.a101, daily_help_id=str(uuid4())), "unknown_daily_help"),
    ]
    good = phone.arrival(world.b201)
    results = await phone.sync(*(event for event, _ in cases), good)
    assert [(r["status"], r["code"]) for r in results[:-1]] == [
        ("rejected", code) for _, code in cases
    ]
    assert results[-1]["status"] == "saved"
    assert await _count(db, GateVisit) == 2

    # Sent again, the refused ones are still explained once each in the audit log.
    await phone.sync(*(event for event, _ in cases))
    kept = await db.scalars(select(AuditEvent).where(AuditEvent.action == "gate.event_rejected"))
    assert sorted((str(k.entity_id), k.details["code"]) for k in kept) == sorted(
        (event["id"], code) for event, code in cases
    )


async def test_another_societys_visit_is_unknown(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    from tests.test_gate_support import set_pin

    await set_pin(db, other.guard_membership_id)
    theirs = await new_phone(client, other)
    await theirs.start_shift(other.guard_membership_id)
    visit = await theirs.arrive(other.a101)
    results = await phone.sync(
        phone.event("left", visit), phone.arrival(world.a101, visit_id=visit)
    )
    assert [r["code"] for r in results] == ["unknown_visit", "not_allowed_now"]


async def test_arrival_waits_and_alerts_only_approvers(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    visit_id = await phone.arrive(world.a102, vehicle_number="mh 12-ab 1234")
    (visit,) = await phone.visits()
    assert visit["status"] == "waiting" and visit["vehicle_number"] == "MH12AB1234"
    assert visit["answer_by"] is not None and visit["gate_name"] == "Main Gate"
    (note,) = await _notes(db, "visitor_waiting")
    assert note.user_id == world.tenant.user_id
    assert note.link == {"screen": "visit", "society_id": str(world.society_id), "id": visit_id}
    jobs = list(await db.scalars(select(Job)))
    assert [job.payload["urgent"] for job in jobs] == [True]


async def test_offline_arrival_is_not_announced_but_asked_about_afterwards(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    arrival = phone.arrival(world.a101, offline=True, at=ago(hours=1))
    await phone.save(arrival)
    assert await _count(db, Notification) == 0
    await phone.save(
        phone.event(
            "approved",
            str(arrival["visit_id"]),
            flat_id=str(world.a101),
            decided_via="phone_call",
        )
    )
    (note,) = await _notes(db, "visitor_check")
    assert note.user_id == world.owner.user_id and "Was this your visitor" in note.body


async def test_status_follows_the_flats(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    visit = await phone.arrive(world.a101, world.b201, kind="delivery")

    def answer(kind: str, flat: Any) -> dict[str, Any]:
        return phone.event(kind, visit, flat_id=str(flat), decided_via="phone_call")

    await phone.save(answer("refused", world.a101))
    assert (await phone.visits())[0]["status"] == "waiting"
    await phone.save(phone.event("no_response", visit, flat_id=str(world.b201)))
    await phone.save(answer("approved", world.b201))
    assert (await phone.visits())[0]["status"] == "approved"
    again = await phone.sync(answer("refused", world.b201))
    assert again[0]["code"] == "not_allowed_now"
    await phone.save(phone.event("entered", visit))
    assert (await phone.visits())[0]["status"] == "inside"
    await phone.save(phone.event("left", visit))
    done = (await phone.visits())[0]
    assert done["status"] == "left" and done["left_at"] and done["answer_by"] is None

    refused = await phone.arrive(world.a101)
    await phone.save(
        phone.event("refused", refused, flat_id=str(world.a101), decided_via="phone_call")
    )
    assert {v["id"]: v["status"] for v in await phone.visits()}[refused] == "refused"


async def test_events_out_of_time_order_are_kept(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    visit = await phone.arrive(world.a101)
    earlier = phone.event("no_response", visit, flat_id=str(world.a101))
    earlier["occurred_at"] = ago(days=1)
    await phone.save(earlier)


async def test_visit_list_drops_what_finished_long_ago(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    arrival = phone.arrival(world.a101, offline=True, at=ago(hours=5))
    visit = str(arrival["visit_id"])
    events = [
        arrival,
        phone.event("approved", visit, flat_id=str(world.a101), decided_via="phone_call"),
        phone.event("entered", visit),
        phone.event("left", visit),
    ]
    for event in events:
        event["occurred_at"] = ago(hours=2)
    await phone.save(*events)
    assert await phone.visits() == []


async def test_photo_is_added_once(client: AsyncClient, db: AsyncSession, monkeypatch: Any) -> None:
    from tests.test_gate_files import fake_files

    stored = fake_files(monkeypatch)
    world, phone = await make_gate(client, db)
    visit = await phone.arrive(world.a101)
    url = f"/api/gate/visits/{visit}/photo"
    upload = {"file": ("v.jpg", b"picture", "image/jpeg")}
    first, second = await asyncio.gather(
        client.post(url, files=upload, headers=phone.headers),
        client.post(url, files=upload, headers=phone.headers),
    )
    assert first.status_code == second.status_code == 200, first.text + second.text
    assert first.json()["photo"] == second.json()["photo"] != None  # noqa: E711
    assert len(stored) == 1
    missing = await client.post(
        f"/api/gate/visits/{uuid4()}/photo", files=upload, headers=phone.headers
    )
    assert missing.status_code == 404
