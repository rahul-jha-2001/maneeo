from datetime import UTC, datetime, timedelta

from httpx import AsyncClient, Response
from pwdlib import PasswordHash
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import SocietyRole
from tests.world import Person, World, login, make_world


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
        ({"role": "guard"}, "pin_required"),
        ({"role": "worker", "phone": "9811111111", "pin": "123456"}, "pin_not_allowed"),
    ):
        response = await _add(client, world, world.admin, **body)
        assert response.status_code == 422, response.text
        assert response.json()["error"]["code"] == code
    secretary = await _add(
        client, world, world.admin, role="secretary", phone="9811111111", block_id=block
    )
    assert secretary.status_code == 201


async def test_guard_works_without_an_account_and_pin_is_hashed(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    added = await _add(client, world, world.admin, role="guard", pin="123456")
    assert added.status_code == 201, added.text
    assert (added.json()["has_joined"], added.json()["phone"]) == (False, None)
    row = await db.get_one(SocietyRole, added.json()["id"])
    assert row.pin_hash is not None and row.pin_hash.startswith("$argon2")
    assert PasswordHash.recommended().verify("123456", row.pin_hash)


async def test_setting_a_pin_clears_the_lock(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    guard_id = world.guard_role_id
    await db.execute(
        update(SocietyRole)
        .where(SocietyRole.id == guard_id)
        .values(pin_failures=5, pin_locked_until=datetime.now(UTC) + timedelta(minutes=15))
    )
    await db.commit()
    url = f"{world.url}/society-roles/{guard_id}/pin"
    body = {"pin": "654321"}
    assert (await client.put(url, headers=world.secretary.headers, json=body)).status_code == 403
    assert (await client.put(url, headers=world.manager.headers, json=body)).status_code == 204
    row = await db.get_one(SocietyRole, guard_id, populate_existing=True)
    assert (row.pin_failures, row.pin_locked_until) == (0, None)
    assert row.pin_hash is not None
    not_guard = f"{world.url}/society-roles/{world.worker.link_id}/pin"
    response = await client.put(not_guard, headers=world.admin.headers, json=body)
    assert response.json()["error"]["code"] == "not_a_guard"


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
