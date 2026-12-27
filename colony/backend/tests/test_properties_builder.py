from uuid import uuid4

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate
from src.properties.models import SocietyCounter
from src.requests.models import ServiceCategory
from src.shared.models import AuditEvent
from tests.world import World, login, make_world


def _org(world: World) -> str:
    return f"/api/organizations/{world.organization_id}"


async def test_new_society_is_ready_to_use(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    response = await client.post(
        f"{_org(world)}/societies",
        headers=world.builder.headers,
        json={"name": "Blue Ridge", "city": "Pune", "pincode": "411001"},
    )
    assert response.status_code == 201, response.text
    society = response.json()
    assert society["organization_id"] == str(world.organization_id)
    assert society["visitor_response_seconds"] == 60

    counters = await db.scalars(
        select(SocietyCounter.name).where(SocietyCounter.society_id == society["id"])
    )
    assert sorted(counters) == ["bill", "receipt", "request"]
    gates = await db.scalars(select(Gate.name).where(Gate.society_id == society["id"]))
    assert list(gates) == ["Main Gate"]
    categories = await db.execute(
        select(ServiceCategory.name, ServiceCategory.target_hours).where(
            ServiceCategory.society_id == society["id"]
        )
    )
    assert {row.name: row.target_hours for row in categories} == {
        "Plumbing": 24,
        "Electrical": 24,
        "Carpentry": 72,
        "Cleaning": 24,
        "Lift": 12,
        "Security": 12,
        "Other": 48,
    }


async def test_viewer_only_lists_and_outsiders_find_nothing(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    other = await make_world(db, "80000000")
    added = await client.post(
        f"{_org(world)}/members",
        headers=world.builder.headers,
        json={"phone": "9811111111", "role": "viewer"},
    )
    assert added.json()["status"] == "invited"
    viewer = await login(client, "+919811111111")

    listed = await client.get(f"{_org(world)}/societies", headers=viewer)
    assert [s["name"] for s in listed.json()] == ["Green Park"]
    body = {"name": "New"}
    created = await client.post(f"{_org(world)}/societies", headers=viewer, json=body)
    assert created.status_code == 403
    assert (await client.get(f"{_org(world)}/members", headers=viewer)).status_code == 403
    member = {"phone": "9822222222", "role": "owner"}
    assert (
        await client.post(f"{_org(world)}/members", headers=viewer, json=member)
    ).status_code == 403

    for person in (other.builder, world.admin, world.owner):
        for path in ("societies", "members"):
            response = await client.get(f"{_org(world)}/{path}", headers=person.headers)
            assert response.status_code == 404
        response = await client.post(f"{_org(world)}/societies", headers=person.headers, json=body)
        assert response.status_code == 404
    response = await client.delete(
        f"{_org(world)}/members/{other.builder.link_id}", headers=world.builder.headers
    )
    assert response.status_code == 404


async def test_organization_member_with_an_account_is_active_at_once(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{_org(world)}/members"
    body = {"phone": world.owner.phone, "role": "owner"}
    added = await client.post(url, headers=world.builder.headers, json=body)
    assert added.status_code == 201
    assert added.json()["status"] == "active"
    assert (await client.get(url, headers=world.owner.headers)).status_code == 200
    again = await client.post(url, headers=world.builder.headers, json=body)
    assert again.status_code == 409
    assert again.json()["error"]["code"] == "already_added"

    removed = await client.delete(f"{url}/{added.json()['id']}", headers=world.builder.headers)
    assert removed.status_code == 204
    assert (await client.get(url, headers=world.owner.headers)).status_code == 404
    assert len((await client.get(url, headers=world.builder.headers)).json()) == 1


async def test_the_last_owner_cannot_be_removed(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"{_org(world)}/members"
    invited = await client.post(
        url, headers=world.builder.headers, json={"phone": "9811111111", "role": "owner"}
    )
    assert invited.status_code == 201
    response = await client.delete(f"{url}/{world.builder.link_id}", headers=world.builder.headers)
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "last_owner"
    missing = await client.delete(f"{url}/{uuid4()}", headers=world.builder.headers)
    assert missing.status_code == 404


async def test_admin_changes_society_settings_and_it_is_audited(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    patch = {"gate_retention_days": 30, "city": "Pune", "name": None}
    for person in (world.manager, world.owner):
        response = await client.patch(world.url, headers=person.headers, json=patch)
        assert response.status_code == 403
    response = await client.patch(world.url, headers=world.admin.headers, json=patch)
    assert response.status_code == 200, response.text
    assert (response.json()["name"], response.json()["gate_retention_days"]) == ("Green Park", 30)
    cleared = await client.patch(world.url, headers=world.builder.headers, json={"city": None})
    assert cleared.json()["city"] is None
    assert (await client.get(world.url, headers=world.tenant.headers)).json()["city"] is None

    details = list(
        await db.scalars(
            select(AuditEvent.details)
            .where(AuditEvent.action == "society.updated")
            .order_by(AuditEvent.created_at)
        )
    )
    assert details == [{"fields": ["city", "gate_retention_days"]}, {"fields": ["city"]}]

    other = await make_world(db, "80000000")
    assert (await client.get(world.url, headers=other.admin.headers)).status_code == 404
    response = await client.patch(world.url, headers=other.admin.headers, json=patch)
    assert response.status_code == 404
