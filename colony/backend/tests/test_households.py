"""Moving out ends the whole household's access, and nobody else's."""

from uuid import UUID

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Society, Vehicle
from src.shared.models import utc_now
from tests.world import World, login, make_world

WIFE = "+919811100001"


async def _tenant_family(client: AsyncClient, world: World) -> dict[str, str]:
    """The tenant of A-102 adds a family member and a car."""
    body = {"flat_id": str(world.a102), "name": "Wife", "phone": WIFE, "relation": "family"}
    added = await client.post(world.url + "/occupancies", headers=world.tenant.headers, json=body)
    assert added.status_code == 201, added.text
    car = {"flat_id": str(world.a102), "number": "UP 16 AB 1234", "kind": "car"}
    saved = await client.post(world.url + "/vehicles", headers=world.tenant.headers, json=car)
    assert saved.status_code == 201, saved.text
    return await login(client, WIFE)


async def _end(client: AsyncClient, world: World, occupancy_id: UUID) -> None:
    response = await client.post(
        f"{world.url}/occupancies/{occupancy_id}/end", headers=world.admin.headers, json={}
    )
    assert response.status_code == 200, response.text


async def test_family_and_vehicles_leave_with_the_tenant(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    wife = await _tenant_family(client, world)
    assert (await client.get(world.url, headers=wife)).status_code == 200
    await _end(client, world, world.tenant.link_id)
    assert (await client.get(world.url, headers=wife)).status_code == 404
    assert (await client.get(world.url, headers=world.landlord.headers)).status_code == 200
    assert await db.scalar(select(func.count()).select_from(Vehicle)) == 0


async def test_old_family_leaves_even_if_the_next_tenant_is_already_added(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    wife = await _tenant_family(client, world)
    phone = "+919811100002"
    body = {"flat_id": str(world.a102), "name": "Next", "phone": phone, "relation": "tenant"}
    added = await client.post(world.url + "/occupancies", headers=world.admin.headers, json=body)
    assert added.status_code == 201, added.text
    await _end(client, world, world.tenant.link_id)
    assert (await client.get(world.url, headers=wife)).status_code == 404
    assert (await client.get(world.url, headers=await login(client, phone))).status_code == 200


async def test_family_leaves_when_the_tenant_deletes_the_account(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    wife = await _tenant_family(client, world)
    assert (await client.delete("/api/me", headers=world.tenant.headers)).status_code == 204
    assert (await client.get(world.url, headers=wife)).status_code == 404


async def test_family_added_by_the_office_belongs_to_who_lives_there(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    body = {"flat_id": str(world.a102), "name": "Son", "phone": WIFE, "relation": "family"}
    added = await client.post(world.url + "/occupancies", headers=world.admin.headers, json=body)
    assert added.status_code == 201, added.text
    son = await login(client, WIFE)
    await _end(client, world, world.landlord.link_id)
    assert (await client.get(world.url, headers=son)).status_code == 200
    await _end(client, world, world.tenant.link_id)
    assert (await client.get(world.url, headers=son)).status_code == 404


async def test_the_last_admin_of_a_handed_over_property_cannot_delete_the_account(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    society = await db.get_one(Society, world.society_id)
    society.organization_id, society.handed_over_at = None, utc_now()
    await db.commit()
    response = await client.delete("/api/me", headers=world.admin.headers)
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "last_admin"
