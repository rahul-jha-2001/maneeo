import csv
import io
from datetime import timedelta
from typing import Any
from uuid import UUID

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateCorrection, GateEvent, GateVisit, VisitorPass
from src.gate.retention import purge_old_visits
from src.shared.jobs import PERIODIC_HANDLERS
from src.shared.models import AuditEvent, utc_now
from tests.test_gate_files import fake_files
from tests.test_gate_support import Phone, ago, make_gate
from tests.world import World, make_world


async def register(client: AsyncClient, world: World, **params: Any) -> list[dict[str, Any]]:
    response = await client.get(f"{world.url}/register", params=params, headers=world.admin.headers)
    assert response.status_code == 200, response.text
    items: list[dict[str, Any]] = response.json()["items"]
    return items


def approve(phone: Phone, visit: str, flat: UUID) -> dict[str, Any]:
    return phone.event("approved", visit, flat_id=str(flat), decided_via="phone_call")


async def test_flags_say_where_to_look_and_page_correctly(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    clean = await phone.arrive(world.b201)

    old = phone.arrival(world.a101, offline=True, at=ago(hours=14))
    odd = str(old["visit_id"])
    call = approve(phone, odd, world.a101)
    enter = phone.event("entered", odd)
    call["occurred_at"] = enter["occurred_at"] = ago(hours=13)
    await phone.save(old, call, enter)
    await client.post(
        f"{world.url}/visits/{odd}/check",
        json={"flat_id": str(world.a101), "check": "disputed"},
        headers=world.owner.headers,
    )
    await phone.start_shift(world.guard_role_id, pin=None)
    unverified = await phone.arrive(world.b201)

    flags = {row["id"]: row["flags"] for row in await register(client, world)}
    assert flags[clean] == []
    assert flags[unverified] == ["pin_not_verified"]
    assert flags[odd] == [
        "recorded_offline",
        "phone_approval",
        "disputed",
        "still_inside",
        "late_upload",
    ]
    first = await client.get(
        f"{world.url}/register?flagged=true&limit=1", headers=world.admin.headers
    )
    assert [r["id"] for r in first.json()["items"]] == [unverified]
    rest = await register(client, world, flagged=True, limit=1, before=first.json()["next_before"])
    assert [r["id"] for r in rest] == [odd]
    assert rest[0]["guard_name"] == "Ramesh" and rest[0]["details_removed"] is False

    today = await client.get(f"{world.url}/register/today", headers=world.manager.headers)
    assert today.json()["inside_now"] == 1 and today.json()["waiting_now"] == 2
    assert today.json()["entries_today"] >= 2 and today.json()["flagged_today"] >= 1


async def test_register_filters(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    cab = await phone.arrive(
        world.a101, kind="cab", vehicle_number="MH12AB1234", visitor_name="Raj"
    )
    parcel = await phone.arrive(world.b201, kind="delivery", company="Flipkart 100%")
    assert [r["id"] for r in await register(client, world, q="mh 12 ab")] == [cab]
    assert [r["id"] for r in await register(client, world, q="flipkart")] == [parcel]
    assert [r["id"] for r in await register(client, world, q="100%")] == [parcel]
    assert await register(client, world, q="%%%") == []
    assert [r["id"] for r in await register(client, world, q="raj")] == [cab]
    assert [r["id"] for r in await register(client, world, flat_id=str(world.a101))] == [cab]
    assert [r["id"] for r in await register(client, world, kind="delivery")] == [parcel]
    assert await register(client, world, start=(utc_now() + timedelta(hours=1)).isoformat()) == []


async def test_corrections_sit_beside_the_original(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    visit = await phone.arrive(world.a101)
    url = f"{world.url}/register/{visit}/corrections"
    admin = world.admin.headers

    async def correct(field: str, value: str) -> Any:
        return await client.post(
            url, json={"field": field, "new_value": value, "reason": "Typo"}, headers=admin
        )

    assert (await correct("left_at", utc_now().isoformat())).status_code == 422
    await phone.save(approve(phone, visit, world.a101), phone.event("entered", visit))
    for field, value in (
        ("left_at", "yesterday"),
        ("left_at", "2026-12-27T10:00:00"),
        ("left_at", ago(days=1)),
        ("party_size", "many"),
        ("party_size", "51"),
        ("visitor_phone", "12"),
    ):
        response = await correct(field, value)
        assert response.status_code == 422, (field, value)
    assert (await correct("left_at", utc_now().isoformat())).status_code == 201
    done = await correct("visitor_name", "Amit Kumaar")
    body = done.json()
    assert body["visitor_name"] == "Amit Kumar" and body["left_at"] is None
    assert [c["field"] for c in body["corrections"]] == ["left_at", "visitor_name"]
    assert body["corrections"][1]["by"] == "Asha Admin" and "corrected" in body["flags"]
    by = {e["kind"]: e["by"] for e in body["events"]}
    assert by["arrived"] == by["approved"] == "Ramesh" and by["corrected"] == "Asha Admin"
    assert [e["device_seq"] for e in body["events"] if e["kind"] == "corrected"] == [None, None]


async def test_register_is_for_the_office(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    visit = await phone.arrive(world.a101)
    body = {"field": "company", "new_value": "x", "reason": "y"}
    paths = ["", f"/{visit}", "/today", f"/gaps?since={utc_now().date()}T00:00:00Z"]
    paths.append(f"/export?start={utc_now().date()}&end={utc_now().date()}")
    for path in paths:
        url = f"{world.url}/register{path}"
        assert (await client.get(url, headers=world.owner.headers)).status_code == 403
        assert (await client.get(url, headers=other.admin.headers)).status_code == 404
    url = f"{world.url}/register/{visit}/corrections"
    assert (await client.post(url, json=body, headers=world.owner.headers)).status_code == 403
    mine = f"{other.url}/register/{visit}"
    assert (await client.get(mine, headers=other.admin.headers)).status_code == 404
    crossed = await client.post(f"{mine}/corrections", json=body, headers=other.admin.headers)
    assert crossed.status_code == 404
    assert (await client.get(f"{other.url}/register", headers=other.admin.headers)).json()[
        "items"
    ] == []


async def test_missing_numbers_are_listed(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    phone.seq = 2
    await phone.arrive(world.a101)  # 3
    await phone.arrive(world.a101)  # 4
    phone.seq = 8
    await phone.arrive(world.a101)  # 9
    response = await client.get(
        f"{world.url}/register/gaps", params={"since": ago(days=1)}, headers=world.admin.headers
    )
    gaps = response.json()
    assert [(g["first_missing"], g["last_missing"]) for g in gaps] == [(1, 2), (5, 8)]
    assert gaps[0]["after"] is None and gaps[1]["after"] is not None
    assert gaps[0]["device_id"] == phone.device_id and gaps[0]["device_label"] == "Phone"
    future = await client.get(
        f"{world.url}/register/gaps",
        params={"since": (utc_now() + timedelta(hours=1)).isoformat()},
        headers=world.admin.headers,
    )
    assert future.json() == []


async def test_export_is_safe_local_and_audited(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    at = "2026-12-20T20:00:00+00:00"  # 01:30 on the 21st in India
    await phone.arrive(world.a101, visitor_name="=HYPERLINK(1)", company="@x", offline=True, at=at)

    async def export(start: str, end: str) -> Any:
        return await client.get(
            f"{world.url}/register/export?start={start}&end={end}", headers=world.admin.headers
        )

    response = await export("2026-12-21", "2026-12-21")
    assert response.status_code == 200
    assert response.content.startswith(b"\xef\xbb\xbf")
    assert "attachment" in response.headers["content-disposition"]
    header, row = list(csv.reader(io.StringIO(response.content.decode("utf-8-sig"))))
    values = dict(zip(header, row, strict=True))
    assert values["Arrived"] == "2026-12-21 01:30"
    assert values["Visitor"] == "'=HYPERLINK(1)" and values["Company"] == "'@x"
    assert values["Flats"] == "A-101 (pending)" and values["Guard"] == "Ramesh"
    assert len((await export("2026-12-20", "2026-12-20")).text.strip().splitlines()) == 1
    assert (await export("2026-09-22", "2026-12-22")).status_code == 200
    assert (await export("2026-09-21", "2026-12-22")).status_code == 422
    assert (await export("2026-12-22", "2026-12-21")).status_code == 422
    audits = list(
        await db.scalars(select(AuditEvent).where(AuditEvent.action == "gate.register_export"))
    )
    assert len(audits) == 3


async def test_retention_removes_personal_details_but_keeps_the_entry(
    client: AsyncClient, db: AsyncSession, monkeypatch: Any
) -> None:
    assert PERIODIC_HANDLERS["gate_retention"][0] == 3600
    stored = fake_files(monkeypatch)
    world, phone = await make_gate(client, db)
    old = await phone.arrive(
        world.a101,
        visitor_phone="9876500000",
        vehicle_number="MH1",
        company="Acme",
        offline=True,
        at=ago(days=91),
    )
    recent = await phone.arrive(world.a101, offline=True, at=ago(days=89))
    await client.post(
        f"/api/gate/visits/{old}/photo",
        files={"file": ("v.jpg", b"x", "image/jpeg")},
        headers=phone.headers,
    )
    await client.post(
        f"{world.url}/register/{old}/corrections",
        json={"field": "visitor_name", "new_value": "Secret", "reason": "Typo"},
        headers=world.admin.headers,
    )

    await purge_old_visits(db)
    await db.commit()
    await purge_old_visits(db)
    await db.commit()

    row = await db.get(GateVisit, UUID(old), populate_existing=True)
    assert row is not None and row.purged_at is not None
    assert (row.visitor_name, row.visitor_phone, row.vehicle_number, row.company) == (None,) * 4
    assert row.photo_file_id is None and list(stored.values()) == [True]
    correction = (await db.scalars(select(GateCorrection))).one()
    assert correction.new_value is None
    purged = list(await db.scalars(select(GateEvent).where(GateEvent.kind == "purged")))
    assert [str(e.visit_id) for e in purged] == [old]
    detail = (await client.get(f"{world.url}/register/{old}", headers=world.admin.headers)).json()
    assert detail["details_removed"] is True and detail["flats"][0]["label"] == "A-101"
    kept = await db.get(GateVisit, UUID(recent))
    assert kept is not None and kept.visitor_name == "Amit Kumar"

    late = await client.post(
        f"/api/gate/visits/{old}/photo",
        files={"file": ("v.jpg", b"x", "image/jpeg")},
        headers=phone.headers,
    )
    assert late.json()["photo"] is None and len(stored) == 1
    refused = await client.post(
        f"{world.url}/register/{old}/corrections",
        json={"field": "company", "new_value": "Back", "reason": "r"},
        headers=world.admin.headers,
    )
    assert refused.status_code == 409


async def test_retention_works_through_more_than_one_batch(
    client: AsyncClient, db: AsyncSession, monkeypatch: Any
) -> None:
    from src.gate import retention

    monkeypatch.setattr(retention, "BATCH", 2)
    world, phone = await make_gate(client, db)
    for _ in range(5):
        await phone.arrive(world.a101, offline=True, at=ago(days=100))
    await purge_old_visits(db)
    await db.commit()
    left = await db.scalars(select(GateVisit).where(GateVisit.purged_at.is_(None)))
    assert list(left) == []


async def test_retention_clears_guest_names_on_old_passes(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    for days in (100, 1):
        db.add(
            VisitorPass(
                society_id=world.society_id,
                flat_id=world.a101,
                created_by_user_id=world.owner.user_id,
                visitor_name="Ravi",
                code=f"{days:06d}",
                valid_from=utc_now() - timedelta(days=days, hours=1),
                valid_until=utc_now() - timedelta(days=days),
            )
        )
    await db.commit()
    await purge_old_visits(db)
    rows = await db.execute(select(VisitorPass.code, VisitorPass.visitor_name))
    assert {row.code: row.visitor_name for row in rows} == {"000100": None, "000001": "Ravi"}


async def test_the_register_can_be_read_for_one_night(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    now = utc_now()
    early, inside, edge = now - timedelta(hours=3), now - timedelta(hours=2), now
    await phone.arrive(world.a101, at=early.isoformat())
    wanted = await phone.arrive(world.a101, at=inside.isoformat())
    await phone.arrive(world.a101, at=edge.isoformat())
    rows = await client.get(
        f"{world.url}/register",
        headers=world.admin.headers,
        params={"start": inside.isoformat(), "end": edge.isoformat()},
    )
    assert [row["id"] for row in rows.json()["items"]] == [wanted]
