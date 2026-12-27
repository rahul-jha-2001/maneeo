from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate
from src.properties.models import SocietyCounter
from src.properties.societies import CATEGORY_HOURS, create_society
from src.requests.models import ServiceCategory
from src.shared.models import AuditEvent
from tests.world import login, make_world


async def test_new_society_is_ready_to_use(client: AsyncClient, db: AsyncSession) -> None:
    society_id = await create_society(
        db, name="Blue Ridge", admin_name="Asha", admin_phone="98111 11111"
    )
    await db.commit()
    counters = await db.scalars(
        select(SocietyCounter.name).where(SocietyCounter.society_id == society_id)
    )
    assert sorted(counters) == ["bill", "receipt", "request"]
    gates = await db.scalars(select(Gate.name).where(Gate.society_id == society_id))
    assert list(gates) == ["Main Gate"]
    categories = await db.scalars(
        select(ServiceCategory.name).where(ServiceCategory.society_id == society_id)
    )
    assert set(categories) == set(CATEGORY_HOURS)

    me = (await client.get("/api/me", headers=await login(client, "+919811111111"))).json()
    assert me["user"]["name"] == "Asha"
    assert [(s["name"], s["roles"][0]["role"]) for s in me["societies"]] == [
        ("Blue Ridge", "admin")
    ]


async def test_one_person_can_be_admin_of_two_societies(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    await create_society(db, name="Blue Ridge", admin_name="X", admin_phone=world.admin.phone)
    await db.commit()
    me = (await client.get("/api/me", headers=world.admin.headers)).json()
    assert [s["name"] for s in me["societies"]] == ["Blue Ridge", "Green Park"]
    assert me["user"]["name"] == "Asha Admin"  # already known, so the name stays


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
    cleared = await client.patch(world.url, headers=world.admin.headers, json={"city": None})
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
