from datetime import UTC, datetime, timedelta

from httpx import AsyncClient, Response
from pwdlib import PasswordHash
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Membership, Society
from tests.world import Person, World, login, make_world


async def _add(client: AsyncClient, world: World, by: Person, **body: object) -> Response:
    return await client.post(
        f"{world.url}/memberships", headers=by.headers, json={"name": "Ravi", **body}
    )


async def test_staff_are_invited_or_active_by_account(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    invited = await _add(client, world, world.admin, role="worker", phone="98111 11111")
    assert invited.status_code == 201, invited.text
    assert (invited.json()["status"], invited.json()["phone"]) == ("invited", "+919811111111")
    active = await _add(client, world, world.admin, role="manager", phone=world.owner.phone)
    assert active.json()["status"] == "active"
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
    assert (added.json()["status"], added.json()["phone"]) == ("active", None)
    row = await db.get_one(Membership, added.json()["id"])
    assert row.pin_hash is not None and row.pin_hash.startswith("$argon2")
    assert PasswordHash.recommended().verify("123456", row.pin_hash)


async def test_setting_a_pin_clears_the_lock(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    guard_id = world.guard_membership_id
    await db.execute(
        update(Membership)
        .where(Membership.id == guard_id)
        .values(pin_failures=5, pin_locked_until=datetime.now(UTC) + timedelta(minutes=15))
    )
    await db.commit()
    url = f"{world.url}/memberships/{guard_id}/pin"
    body = {"pin": "654321"}
    assert (await client.put(url, headers=world.manager.headers, json=body)).status_code == 403
    assert (await client.put(url, headers=world.admin.headers, json=body)).status_code == 204
    row = await db.get_one(Membership, guard_id, populate_existing=True)
    assert (row.pin_failures, row.pin_locked_until) == (0, None)
    assert row.pin_hash is not None
    not_guard = f"{world.url}/memberships/{world.worker.link_id}/pin"
    response = await client.put(not_guard, headers=world.admin.headers, json=body)
    assert response.json()["error"]["code"] == "not_a_guard"


async def test_only_admins_manage_staff(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    listed = await client.get(f"{world.url}/memberships", headers=world.manager.headers)
    assert {m["role"] for m in listed.json()} == {
        "admin",
        "manager",
        "secretary",
        "worker",
        "guard",
    }
    response = await client.get(f"{world.url}/memberships", headers=world.worker.headers)
    assert response.status_code == 403
    added = await _add(client, world, world.manager, role="worker", phone="9811111111")
    assert added.status_code == 403
    url = f"{world.url}/memberships/{world.worker.link_id}"
    assert (await client.delete(url, headers=world.manager.headers)).status_code == 403
    assert (await client.delete(url, headers=world.admin.headers)).status_code == 204
    assert (await client.get(world.url, headers=world.worker.headers)).status_code == 404
    assert (await client.delete(url, headers=world.admin.headers)).status_code == 404
    listed = await client.get(f"{world.url}/memberships", headers=world.admin.headers)
    assert "worker" not in {m["role"] for m in listed.json()}


async def test_a_society_without_a_builder_keeps_one_admin(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{world.url}/memberships/{world.admin.link_id}"
    await db.execute(
        update(Society)
        .where(Society.id == world.society_id)
        .values(organization_id=None, handed_over_at=datetime.now(UTC))
    )
    await db.commit()
    # An invited admin cannot run the society yet.
    invited = await _add(client, world, world.admin, role="admin", phone="9811111111")
    assert invited.status_code == 201
    response = await client.delete(url, headers=world.admin.headers)
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "last_admin"
    await login(client, "+919811111111")
    assert (await client.delete(url, headers=world.admin.headers)).status_code == 204


async def test_a_builders_society_may_have_no_admin(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"{world.url}/memberships/{world.admin.link_id}"
    assert (await client.delete(url, headers=world.builder.headers)).status_code == 204
