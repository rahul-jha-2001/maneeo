from uuid import uuid4

from httpx import AsyncClient, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate, GuardShift
from src.identity.models import User
from src.properties.models import SocietyRole
from src.shared.models import utc_now
from tests.world import STARTED, Person, World, login, make_world


async def _add(client: AsyncClient, world: World, by: Person, **body: object) -> Response:
    return await client.post(
        f"{world.url}/society-roles", headers=by.headers, json={"name": "Ravi", **body}
    )


async def test_staff_are_linked_by_phone(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    new = (await _add(client, world, world.admin, role="worker", phone="98111 11111")).json()
    assert (new["name"], new["phone"], new["has_joined"]) == ("Ravi", "+919811111111", False)
    known = (await _add(client, world, world.admin, role="manager", phone=world.owner.phone)).json()
    # The number belongs to someone already known, who keeps their own name.
    assert (known["user_id"], known["name"]) == (str(world.owner.user_id), "Omkar Owner")
    assert known["has_joined"] is True
    assert (await client.get(f"{world.url}/flats", headers=world.owner.headers)).status_code == 200
    repeated = await _add(client, world, world.admin, role="worker", phone="9811111111")
    assert repeated.json()["error"]["code"] == "already_added"


async def test_each_role_needs_exactly_its_own_details(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    block = str(world.block_a)
    for body, code in (
        ({"role": "secretary", "phone": "9811111111"}, "block_required"),
        ({"role": "worker", "phone": "9811111111", "block_id": block}, "block_not_allowed"),
        ({"role": "worker"}, "phone_required"),
        ({"role": "guard"}, "phone_required"),
    ):
        response = await _add(client, world, world.admin, **body)
        assert response.status_code == 422, response.text
        assert response.json()["error"]["code"] == code
    secretary = await _add(
        client, world, world.admin, role="secretary", phone="9811111111", block_id=block
    )
    assert secretary.status_code == 201
    guard = await _add(client, world, world.admin, role="guard", phone="9822222222")
    assert guard.status_code == 201
    assert (guard.json()["phone"], guard.json()["has_joined"]) == ("+919822222222", False)


async def test_existing_guard_without_phone_gets_one_on_person_page(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    old_guard = User(id=uuid4(), display_name="Old Guard")
    db.add(old_guard)
    await db.flush()
    role = SocietyRole(
        id=uuid4(),
        society_id=world.society_id,
        user_id=old_guard.id,
        role="guard",
        starts_on=STARTED,
    )
    db.add(role)
    await db.commit()

    listed = (await client.get(f"{world.url}/society-roles", headers=world.manager.headers)).json()
    found = next(r for r in listed if r["user_id"] == str(old_guard.id))
    assert (found["phone"], found["has_joined"]) == (None, False)

    patched = await client.patch(
        f"{world.url}/people/{old_guard.id}",
        json={"phone": "9833333333"},
        headers=world.manager.headers,
    )
    assert patched.status_code == 200, patched.text
    assert patched.json()["phone"] == "+919833333333"
    headers = await login(client, "+919833333333")
    assert (await client.get(f"{world.url}/gate/desk", headers=headers)).status_code == 200


async def test_removing_role_or_account_ends_open_shift_unless_other_role_has_gate_entry(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    gate = Gate(id=uuid4(), society_id=world.society_id, name="Main Gate")
    db.add(gate)
    await db.commit()

    # Guard only: removing guard role ends the open shift.
    shift_id = uuid4()
    started = await client.post(
        f"{world.url}/gate/shifts",
        json={"id": str(shift_id), "gate_id": str(gate.id)},
        headers=world.guard.headers,
    )
    assert started.status_code == 201
    removed = await client.delete(
        f"{world.url}/society-roles/{world.guard.link_id}", headers=world.admin.headers
    )
    assert removed.status_code == 204
    shift = await db.get_one(GuardShift, shift_id, populate_existing=True)
    assert shift.ended_at is not None

    # Manager + guard: removing guard keeps manager's gate_entry so the open shift stays open.
    extra_guard = await _add(client, world, world.admin, role="guard", phone=world.manager.phone)
    assert extra_guard.status_code == 201
    mgr_shift = uuid4()
    assert (
        await client.post(
            f"{world.url}/gate/shifts",
            json={"id": str(mgr_shift), "gate_id": str(gate.id)},
            headers=world.manager.headers,
        )
    ).status_code == 201
    assert (
        await client.delete(
            f"{world.url}/society-roles/{extra_guard.json()['id']}", headers=world.admin.headers
        )
    ).status_code == 204
    still_open = await db.get_one(GuardShift, mgr_shift, populate_existing=True)
    assert still_open.ended_at is None

    # Deleting one's account ends all open shifts.
    before = utc_now()
    assert (await client.delete("/api/me", headers=world.manager.headers)).status_code == 204
    closed = await db.get_one(GuardShift, mgr_shift, populate_existing=True)
    assert closed.ended_at is not None and closed.ended_at >= before
    assert (
        list(await db.scalars(select(GuardShift.ended_at).where(GuardShift.ended_at.is_(None))))
        == []
    )


async def test_managers_handle_workers_and_guards_only(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    listed = await client.get(f"{world.url}/society-roles", headers=world.manager.headers)
    assert {m["role"] for m in listed.json()} == {
        "admin",
        "manager",
        "secretary",
        "worker",
        "guard",
    }
    response = await client.get(f"{world.url}/society-roles", headers=world.worker.headers)
    assert response.status_code == 403
    added = await _add(client, world, world.manager, role="worker", phone="9811111111")
    assert added.status_code == 201
    for role, extra in (
        ("admin", {}),
        ("manager", {}),
        ("accountant", {}),
        ("secretary", {"block_id": str(world.block_a)}),
    ):
        body = {"role": role, "phone": "9822222222", **extra}
        assert (await _add(client, world, world.manager, **body)).status_code == 403, role
        assert (await _add(client, world, world.worker, **body)).status_code == 403
    url = f"{world.url}/society-roles/{world.admin.link_id}"
    assert (await client.delete(url, headers=world.manager.headers)).status_code == 403
    url = f"{world.url}/society-roles/{world.worker.link_id}"
    assert (await client.delete(url, headers=world.manager.headers)).status_code == 204
    assert (await client.get(world.url, headers=world.worker.headers)).status_code == 404
    assert (await client.delete(url, headers=world.admin.headers)).status_code == 404
    listed = await client.get(f"{world.url}/society-roles", headers=world.admin.headers)
    assert str(world.worker.user_id) not in {m["user_id"] for m in listed.json()}


async def test_a_society_keeps_one_admin_who_can_log_in(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{world.url}/society-roles/{world.admin.link_id}"
    # An admin who never logged in cannot run the society yet.
    invited = await _add(client, world, world.admin, role="admin", phone="9811111111")
    assert invited.status_code == 201
    response = await client.delete(url, headers=world.admin.headers)
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "last_admin"
    await login(client, "+919811111111")
    assert (await client.delete(url, headers=world.admin.headers)).status_code == 204
