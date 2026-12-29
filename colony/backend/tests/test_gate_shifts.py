import asyncio
from typing import Any
from uuid import uuid4

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate, GuardShift
from src.identity.models import User
from src.properties.models import SocietyRole
from src.shared.logging import configure_logging
from src.shared.models import AuditEvent, utc_now
from tests.test_gate_passes import make_help, make_pass
from tests.test_gate_support import ago, at_time, ensure_gate, later, login_guard, make_gate
from tests.world import STARTED, Person, World, make_world


async def _add_guard(db: AsyncSession, world: World, name: str, phone: str) -> Person:
    user = User(id=uuid4(), firebase_uid=phone.removeprefix("+"), phone=phone, display_name=name)
    db.add(user)
    await db.flush()
    role = SocietyRole(
        id=uuid4(), society_id=world.society_id, user_id=user.id, role="guard", starts_on=STARTED
    )
    db.add(role)
    await db.commit()
    return Person(user.id, phone, role.id)


async def test_every_role_permissions_for_gate_entry_and_register(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    accountant_user = User(
        id=uuid4(),
        firebase_uid="919000000099",
        phone="+919000000099",
        display_name="Anil Accountant",
    )
    db.add(accountant_user)
    await db.flush()
    acc_role = SocietyRole(
        id=uuid4(),
        society_id=world.society_id,
        user_id=accountant_user.id,
        role="accountant",
        starts_on=STARTED,
    )
    db.add(acc_role)
    await db.commit()
    accountant = Person(accountant_user.id, "+919000000099", acc_role.id)

    visit = await guard.arrive(world.a101)
    shift_body = {"id": str(uuid4()), "gate_id": guard.gate_id}
    upload = {"file": ("v.jpg", b"x", "image/jpeg")}
    roles = [
        (world.admin, True, True, True),
        (world.manager, True, True, False),
        (world.guard, True, False, False),
        (world.secretary, False, False, False),
        (accountant, False, False, False),
        (world.worker, False, False, False),
        (world.owner, False, False, False),
    ]
    for person, can_entry, can_register, can_settings in roles:
        h = person.headers
        assert (await client.get(f"{world.url}/gates", headers=h)).status_code == (
            200 if can_entry else 403
        )
        assert (await client.get(f"{world.url}/gate/desk", headers=h)).status_code == (
            200 if can_entry else 403
        )
        assert (await client.get(f"{world.url}/gate/visits", headers=h)).status_code == (
            200 if can_entry else 403
        )
        assert (
            await client.post(f"{world.url}/gate/shifts", json=shift_body, headers=h)
        ).status_code in ((201, 409) if can_entry else (403,))
        assert (
            await client.post(
                f"{world.url}/files", params={"purpose": "visitor"}, files=upload, headers=h
            )
        ).status_code in ((201, 415) if can_entry else (403,))

        assert (await client.get(f"{world.url}/register", headers=h)).status_code == (
            200 if can_register else 403
        )
        assert (await client.get(f"{world.url}/register/today", headers=h)).status_code == (
            200 if can_register else 403
        )
        export = await client.get(
            f"{world.url}/register/export?start={utc_now().date()}&end={utc_now().date()}",
            headers=h,
        )
        assert export.status_code == (200 if can_register else 403)
        corr = await client.post(
            f"{world.url}/register/{visit}/corrections",
            json={"field": "company", "new_value": "x", "reason": "r"},
            headers=h,
        )
        assert corr.status_code == (201 if can_register else 403)
        gate_create = await client.post(
            f"{world.url}/gates", json={"name": f"G-{person.user_id}"}, headers=h
        )
        assert gate_create.status_code == (201 if can_settings else 403)

    # Outsider gets 404, and old gate-phone endpoints are gone.
    assert (await client.get(f"{world.url}/gates", headers=other.guard.headers)).status_code == 404
    assert (
        await client.get(f"{world.url}/gate/desk", headers=other.admin.headers)
    ).status_code == 404
    for old_method, old_path in (
        ("POST", "/api/gate/enrol"),
        ("GET", "/api/gate/data"),
        ("POST", "/api/gate/sync"),
        ("GET", f"{world.url}/gate-devices"),
        ("PUT", f"{world.url}/society-roles/{world.guard_role_id}/pin"),
    ):
        assert (
            await client.request(old_method, old_path, headers=world.admin.headers)
        ).status_code in (
            404,
            405,
        )


async def test_gate_desk_lists_active_gates_and_flats_without_numbers_or_codes(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    inactive = Gate(id=uuid4(), society_id=world.society_id, name="Back Gate", is_active=False)
    db.add(inactive)
    await db.commit()
    await make_pass(client, world, world.owner, world.a101)
    await make_help(client, world, world.a101)

    desk = await guard.desk()
    assert desk["shift"]["id"] == guard.shift_id
    assert desk["shift"]["gate_name"] == "Main Gate"
    assert desk["shift"]["guard_name"] == "Ramesh"
    assert [g["name"] for g in desk["gates"]] == ["Main Gate"]
    assert [f["label"] for f in desk["flats"]] == ["A-101", "A-102", "B-201"]
    assert desk["flats"][1]["resident_names"] == ["Tarun Tenant"]
    assert desk["flats"][0]["can_ask_in_app"] is True
    assert "passes" not in desk and "daily_help" not in desk
    raw = (await client.get(f"{guard.url}/desk", headers=guard.headers)).text
    for person in (world.owner, world.tenant, world.neighbour):
        assert person.phone not in raw

    await guard.end_shift()
    assert (await guard.desk())["shift"] is None


async def test_shift_lifecycle_concurrency_and_two_guards_at_one_gate(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    other_gate = await ensure_gate(client, other)
    inactive = Gate(id=uuid4(), society_id=world.society_id, name="Closed", is_active=False)
    db.add(inactive)
    await db.commit()

    # Unknown or inactive gate -> 404 gate_not_found.
    for bad_gate in (uuid4(), other_gate, inactive.id):
        res = await guard.start_shift(bad_gate)
        assert res.status_code == 404 and res.json()["error"]["code"] == "gate_not_found"

    # Same shift id again returns the saved one; someone else's id -> 409 id_taken.
    again = await guard.start_shift(shift_id=guard.shift_id)
    assert again.status_code == 201 and again.json()["id"] == guard.shift_id

    second_person = await _add_guard(db, world, "Suresh", "+919000000088")
    guard2 = await login_guard(client, world, second_person, start_shift=False)
    taken = await guard2.start_shift(shift_id=guard.shift_id)
    assert taken.status_code == 409 and taken.json()["error"]["code"] == "id_taken"

    # Two guards can be on shift at the SAME gate simultaneously, and act on each other's visits.
    started2 = await guard2.start_shift()
    assert started2.status_code == 201
    visit = await guard.arrive(world.a101)
    assert (await guard2.phone_answer(visit, world.a101, "approved")).status_code == 200
    assert (await guard2.enter(visit)).status_code == 200
    assert (await guard.leave(visit)).status_code == 200

    # Concurrent starts for the same user never 500 and leave one open shift.
    same_id = uuid4()
    one, two = await asyncio.gather(
        guard.start_shift(shift_id=same_id), guard.start_shift(shift_id=same_id)
    )
    assert one.status_code == two.status_code == 201
    r1, r2 = await asyncio.gather(guard.start_shift(), guard.start_shift())
    assert r1.status_code == r2.status_code == 201
    open_count = await db.scalar(
        select(func.count())
        .select_from(GuardShift)
        .where(GuardShift.user_id == guard.user_id, GuardShift.ended_at.is_(None))
    )
    assert open_count == 1

    # Ending a shift is repeatable; cannot end someone else's shift.
    assert (await guard.end_shift(guard2.shift_id)).status_code == 404
    end1 = await guard.end_shift()
    end2 = await guard.end_shift()
    assert end1.status_code == end2.status_code == 200
    assert end1.json()["ended_at"] == end2.json()["ended_at"] is not None


async def test_no_shift_or_ended_shift_blocks_entry_and_lookups(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    visit = await guard.arrive(world.a101)
    await guard.end_shift()

    # Lists and desk still work without an open shift.
    assert (await client.get(f"{guard.url}/visits", headers=guard.headers)).status_code == 200
    assert (await client.get(f"{guard.url}/desk", headers=guard.headers)).status_code == 200

    calls = [
        guard.post_visit(world.a101),
        guard.ask_again(visit),
        guard.enter(visit),
        guard.leave(visit),
        guard.turn_away(visit),
        guard.phone_answer(visit, world.a101),
        client.post(
            f"{guard.url}/visits/{visit}/call-number",
            json={"flat_id": str(world.a101)},
            headers=guard.headers,
        ),
        client.post(f"{guard.url}/codes", json={"code": "1234"}, headers=guard.headers),
        client.get(
            f"{guard.url}/known-visitor",
            params={"phone": "9876543210"},
            headers=guard.headers,
        ),
    ]
    for res in await asyncio.gather(*calls):
        assert res.status_code == 409, res.text
        assert res.json()["error"]["code"] == "no_open_shift"


async def test_call_number_needs_shift_and_waiting_visit_and_is_audited(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    fresh = await guard.arrive(world.a102)
    early = await client.post(
        f"{guard.url}/visits/{fresh}/call-number",
        json={"flat_id": str(world.a102)},
        headers=guard.headers,
    )
    assert early.status_code == 409 and early.json()["error"]["code"] == "ask_app_first"

    visit_id = await guard.arrive(world.a102, at=ago(minutes=2))
    res = await client.post(
        f"{guard.url}/visits/{visit_id}/call-number",
        json={"flat_id": str(world.a102)},
        headers=guard.headers,
    )
    assert res.status_code == 200
    assert res.json() == {"name": "Tarun Tenant", "phone": world.tenant.phone}
    audit = (
        await db.scalars(select(AuditEvent).where(AuditEvent.action == "gate.call_number"))
    ).one()
    assert audit.actor_user_id == guard.user_id
    assert world.tenant.phone not in str(audit.details)

    wrong_flat = await client.post(
        f"{guard.url}/visits/{visit_id}/call-number",
        json={"flat_id": str(world.a101)},
        headers=guard.headers,
    )
    assert wrong_flat.status_code == 404
    assert (await guard.phone_answer(visit_id, world.a102, "approved")).status_code == 200
    late = await client.post(
        f"{guard.url}/visits/{visit_id}/call-number",
        json={"flat_id": str(world.a102)},
        headers=guard.headers,
    )
    assert late.status_code == 409 and late.json()["error"]["code"] == "not_waiting"


async def test_code_lookups_explain_passes_and_rate_limit_guessing(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    now_pass = (await make_pass(client, world, world.owner, world.a101)).json()
    future_pass = (
        await make_pass(
            client,
            world,
            world.owner,
            world.a101,
            valid_from=later(hours=2),
            valid_until=later(days=1),
        )
    ).json()
    used_pass = (await make_pass(client, world, world.owner, world.a101)).json()
    await guard.arrive(world.a101, pass_id=used_pass["id"])
    foreign_pass = (await make_pass(client, other, other.owner, other.a101)).json()
    helper = await make_help(client, world, world.a101)

    async def lookup(code: str) -> Any:
        return await client.post(f"{guard.url}/codes", json={"code": code}, headers=guard.headers)

    # Usable pass uses "pass" JSON key.
    res_pass = await lookup(now_pass["code"])
    assert res_pass.status_code == 200
    assert res_pass.json()["pass"]["id"] == now_pass["id"]
    assert res_pass.json()["daily_help"] is None

    # Active daily help.
    res_help = await lookup(helper["code"])
    assert res_help.status_code == 200
    assert res_help.json()["daily_help"]["id"] == helper["id"]
    assert res_help.json()["pass"] is None

    # Specific 404 reasons + foreign pass is unknown.
    assert (await lookup(future_pass["code"])).json()["error"]["code"] == "pass_not_yet"
    assert (await lookup(used_pass["code"])).json()["error"]["code"] == "pass_used"
    assert (await lookup(foreign_pass["code"])).json()["error"]["code"] == "code_not_found"

    # 3 wrong codes already above; 7 more reaches 10. 11th returns 429 even for a valid code.
    for n in range(7):
        wrong = await lookup(f"99{n:02d}")
        assert wrong.status_code == 404 and wrong.json()["error"]["code"] == "code_not_found"
    blocked = await lookup(now_pass["code"])
    assert blocked.status_code == 429 and blocked.json()["error"]["code"] == "too_many_codes"

    # After 10 minutes, looking up works again.
    ok_later = await at_time(later(minutes=11), lambda: lookup(now_pass["code"]))
    assert ok_later.status_code == 200


async def test_known_visitor_returns_latest_unpurged_and_is_not_logged(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    other_guard = await login_guard(client, other, other.guard)
    secret_phone = "9876543210"

    await guard.arrive(
        world.a101,
        visitor_name="Old Name",
        visitor_phone=secret_phone,
        company="OldCo",
        vehicle_number="mh 12 ab 1111",
        at=ago(days=100),
    )
    await guard.arrive(
        world.a101,
        visitor_name="Latest Name",
        visitor_phone=secret_phone,
        company="NewCo",
        vehicle_number="mh 12 ab 2222",
        at=ago(days=95),
    )
    # Another society's visit with same phone does not leak here.
    await other_guard.arrive(
        other.a101, visitor_name="Other", visitor_phone="9876500001", at=ago(minutes=5)
    )

    records: list[dict[str, Any]] = []
    configure_logging(log_format="json", level="INFO", sink=records.append)
    try:
        res = await client.get(
            f"{guard.url}/known-visitor",
            params={"phone": "098765-43210"},
            headers=guard.headers,
        )
    finally:
        configure_logging(log_format="console", level="INFO")

    assert res.status_code == 200
    assert res.json() == {
        "visitor_name": "Latest Name",
        "company": "NewCo",
        "vehicle_number": "MH12AB2222",
    }
    assert secret_phone not in str(records) and "+919876543210" not in str(records)

    missing = await client.get(
        f"{guard.url}/known-visitor", params={"phone": "9876500001"}, headers=guard.headers
    )
    assert missing.status_code == 404 and missing.json()["error"]["code"] == "visitor_not_found"

    # After purge, known-visitor returns 404.
    from src.gate.retention import purge_old_visits

    await purge_old_visits(db)
    await db.commit()
    purged = await client.get(
        f"{guard.url}/known-visitor", params={"phone": secret_phone}, headers=guard.headers
    )
    assert purged.status_code == 404 and purged.json()["error"]["code"] == "visitor_not_found"
