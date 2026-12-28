import asyncio
from datetime import timedelta
from uuid import uuid4

from httpx import AsyncClient
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateDevice
from src.properties.models import SocietyRole
from src.shared.models import AuditEvent, utc_now
from tests.test_gate_support import PIN, ago, make_gate, new_phone
from tests.world import make_world


async def _code(client: AsyncClient, url: str, headers: dict[str, str]) -> tuple[str, str]:
    gate = await client.post(f"{url}/gates", json={"name": "North"}, headers=headers)
    device = await client.post(
        f"{url}/gate-devices", json={"gate_id": gate.json()["id"], "label": "P"}, headers=headers
    )
    assert device.status_code == 201, device.text
    assert device.json()["state"] == "waiting"
    return device.json()["id"], device.json()["enrol_code"]


async def test_enrolment_code_is_long_works_once_and_is_stored_hashed(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    device_id, code = await _code(client, world.url, world.admin.headers)
    assert len(code) == 32
    first, second = await asyncio.gather(
        client.post("/api/gate/enrol", json={"enrol_code": code}),
        client.post("/api/gate/enrol", json={"enrol_code": code}),
    )
    assert sorted([first.status_code, second.status_code]) == [200, 401]
    token = (first if first.status_code == 200 else second).json()["token"]
    assert len(token) == 43
    device = (await db.scalars(select(GateDevice))).one()
    assert device.token_hash not in (None, token) and device.enrol_code_hash is None
    listed = (await client.get(f"{world.url}/gate-devices", headers=world.admin.headers)).json()
    assert [(d["id"], d["state"]) for d in listed] == [(device_id, "active")]


async def test_enrolment_code_expires_after_fifteen_minutes(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    _, code = await _code(client, world.url, world.admin.headers)
    device = (await db.scalars(select(GateDevice))).one()
    assert device.enrol_expires_at is not None
    assert timedelta(minutes=14) < device.enrol_expires_at - utc_now() <= timedelta(minutes=15)
    await db.execute(update(GateDevice).values(enrol_expires_at=utc_now() - timedelta(seconds=1)))
    await db.commit()
    response = await client.post("/api/gate/enrol", json={"enrol_code": code})
    assert response.status_code == 401


async def test_revoked_phone_is_shut_out(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    assert (await client.get("/api/gate/data", headers=phone.headers)).status_code == 200
    revoked = await client.post(
        f"{world.url}/gate-devices/{phone.device_id}/revoke", headers=world.admin.headers
    )
    assert revoked.json()["state"] == "revoked"
    assert (await client.get("/api/gate/data", headers=phone.headers)).status_code == 401


async def test_only_admins_manage_gate_phones(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    manager = world.manager.headers
    assert (await client.get(f"{world.url}/gates", headers=manager)).status_code == 200
    assert (await client.get(f"{world.url}/gates", headers=world.owner.headers)).status_code == 403
    for response in (
        await client.post(f"{world.url}/gates", json={"name": "X"}, headers=manager),
        await client.get(f"{world.url}/gate-devices", headers=manager),
        await client.post(f"{world.url}/gate-devices/{phone.device_id}/revoke", headers=manager),
    ):
        assert response.status_code == 403
    outsider = other.admin.headers
    assert (await client.get(f"{world.url}/gates", headers=outsider)).status_code == 404
    stolen = await client.post(
        f"{other.url}/gate-devices/{phone.device_id}/revoke", headers=outsider
    )
    assert stolen.status_code == 404
    foreign_gate = await client.post(
        f"{other.url}/gate-devices",
        json={"gate_id": phone.gate_id, "label": "x"},
        headers=outsider,
    )
    assert foreign_gate.status_code == 404
    repeat = await client.post(
        f"{world.url}/gates", json={"name": "Main Gate"}, headers=world.admin.headers
    )
    assert repeat.status_code == 409 and repeat.json()["error"]["code"] == "gate_name_taken"


async def test_gate_data_holds_what_the_guard_searches_and_no_resident_numbers(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    await phone.arrive(world.a101)
    response = await client.get("/api/gate/data", headers=phone.headers)
    data = response.json()
    assert data["visitor_response_seconds"] == 60
    assert data["guards"] == [{"role_id": str(world.guard_role_id), "name": "Ramesh"}]
    assert [f["label"] for f in data["flats"]] == ["A-101", "A-102", "B-201"]
    assert data["flats"][1]["resident_names"] == ["Tarun Tenant"]
    assert data["flats"][0]["can_ask_in_app"] is True
    for person in (world.owner, world.tenant, world.neighbour):
        assert person.phone not in response.text
    device = (await db.scalars(select(GateDevice))).one()
    assert device.last_seen_at is not None


async def test_a_shift_needs_a_pin_and_may_be_sent_again(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    first = phone.shift_id
    again = await phone.start_shift(world.guard_role_id, id=first)
    assert again["status"] == 201 and again["guard_name"] == "Ramesh"
    without = await client.post(
        "/api/gate/shifts",
        json={"id": str(uuid4()), "role_id": str(world.guard_role_id)},
        headers=phone.headers,
    )
    assert without.status_code == 422
    ended = await client.post(f"/api/gate/shifts/{first}/end", headers=phone.headers)
    assert ended.json()["ended_at"] is not None
    unknown = await client.post(f"/api/gate/shifts/{uuid4()}/end", headers=phone.headers)
    assert unknown.status_code == 404


async def test_five_wrong_pins_lock_the_guard(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    guard = world.guard_role_id
    for _ in range(4):
        wrong = await phone.start_shift(guard, pin="000000")
        assert wrong["status"] == 401 and wrong["error"]["code"] == "wrong_pin"
    society_role = await db.get(SocietyRole, guard)
    assert society_role is not None and society_role.pin_failures == 4
    fifth = await phone.start_shift(guard, pin="000000")
    assert fifth["status"] == 429 and fifth["error"]["code"] == "pin_locked"
    right = await phone.start_shift(guard, pin=PIN)
    assert right["status"] == 429
    await db.refresh(society_role)
    assert society_role.pin_locked_until is not None
    assert (
        timedelta(minutes=14) < society_role.pin_locked_until - utc_now() <= timedelta(minutes=15)
    )
    society_role.pin_locked_until = utc_now() - timedelta(seconds=1)
    await db.commit()
    assert (await phone.start_shift(guard))["status"] == 201


async def test_a_right_pin_resets_the_count_and_parallel_guesses_all_count(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    other = await new_phone(client, world)
    guard = world.guard_role_id
    await phone.start_shift(guard, pin="000000")
    assert (await phone.start_shift(guard))["status"] == 201
    results = await asyncio.gather(
        *(p.start_shift(guard, pin="111111") for p in [phone, other] * 3)
    )
    assert sorted(r["status"] for r in results) == [401] * 4 + [429] * 2


async def test_next_shift_ends_the_open_one(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    first = phone.shift_id
    await phone.start_shift(world.guard_role_id)
    shown = await phone.start_shift(world.guard_role_id, id=first)
    assert shown["ended_at"] is not None


async def test_shift_for_a_stranger_is_refused(client: AsyncClient, db: AsyncSession) -> None:
    world, phone = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    await db.commit()
    for society_role in (other.guard_role_id, world.worker.link_id):
        response = await phone.start_shift(society_role)
        assert response["status"] == 404


async def test_call_number_needs_a_shift_and_a_waiting_visit_and_is_audited(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, phone = await make_gate(client, db)
    fresh = await phone.arrive(world.a102)
    body = {"shift_id": phone.shift_id, "visit_id": fresh, "flat_id": str(world.a102)}
    early = await client.post("/api/gate/call-number", json=body, headers=phone.headers)
    assert early.status_code == 409 and early.json()["error"]["code"] == "ask_app_first"
    visit_id = await phone.arrive(world.a102, at=ago(minutes=2))
    body["visit_id"] = visit_id
    response = await client.post("/api/gate/call-number", json=body, headers=phone.headers)
    assert response.json() == {"name": "Tarun Tenant", "phone": world.tenant.phone}
    audit = (
        await db.scalars(select(AuditEvent).where(AuditEvent.action == "gate.call_number"))
    ).one()
    assert world.tenant.phone not in str(audit.details)

    wrong_flat = await client.post(
        "/api/gate/call-number", json=body | {"flat_id": str(world.a101)}, headers=phone.headers
    )
    assert wrong_flat.status_code == 404
    await phone.save(
        phone.event("approved", visit_id, flat_id=str(world.a102), decided_via="phone_call")
    )
    late = await client.post("/api/gate/call-number", json=body, headers=phone.headers)
    assert late.status_code == 409 and late.json()["error"]["code"] == "not_waiting"
    await client.post(f"/api/gate/shifts/{phone.shift_id}/end", headers=phone.headers)
    closed = await client.post("/api/gate/call-number", json=body, headers=phone.headers)
    assert closed.status_code == 409 and closed.json()["error"]["code"] == "no_open_shift"
