"""A person's own page: what each viewer sees, and who may change a name or number."""

from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.societies import create_society
from tests.world import Person, World, login, make_world

PHONE = "+919811111111"


async def see(client: AsyncClient, world: World, by: Person, user_id: object) -> Response:
    return await client.get(f"{world.url}/people/{user_id}", headers=by.headers)


async def change(
    client: AsyncClient, world: World, by: Person, user_id: object, **body: str
) -> Response:
    return await client.patch(f"{world.url}/people/{user_id}", headers=by.headers, json=body)


async def add(client: AsyncClient, world: World, path: str, **body: Any) -> dict[str, Any]:
    body = {"name": "Ravi", "phone": PHONE, **body}
    response = await client.post(f"{world.url}/{path}", headers=world.admin.headers, json=body)
    assert response.status_code == 201, response.text
    result: dict[str, Any] = response.json()
    return result


async def test_a_page_shows_only_what_the_viewer_may_see(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    # The tenant of A-102 is also family in B-201.
    await add(
        client,
        world,
        "flat-users",
        phone=world.tenant.phone,
        flat_id=str(world.b201),
        relation="family",
    )
    everything = {"A-102", "B-201"}
    for viewer, flats, phone in (
        (world.admin, everything, True),
        (world.manager, everything, True),
        (world.tenant, everything, True),
        (world.secretary, {"A-102"}, True),
        (world.landlord, {"A-102"}, True),
        (world.neighbour, {"B-201"}, True),
    ):
        page = (await see(client, world, viewer, world.tenant.user_id)).json()
        assert page["name"] == "Tarun Tenant"
        assert {f["label"] for f in page["flats"]} == flats, viewer.phone
        assert (page["phone"] is not None) is phone
    # No shared flat and no job: a stranger to them.
    for viewer in (world.owner, world.worker):
        assert (await see(client, world, viewer, world.tenant.user_id)).status_code == 404

    # Everyone may see who works here, without their number.
    for viewer in (world.owner, world.worker, world.secretary):
        page = (await see(client, world, viewer, world.manager.user_id)).json()
        assert [r["role"] for r in page["roles"]] == ["manager"]
        assert (page["name"], page["phone"], page["flats"]) == ("Mohan Manager", None, [])


async def test_other_societies_and_unknown_people_are_not_found(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    other = await make_world(db, "80000000")
    for user_id in (other.owner.user_id, uuid4()):
        assert (await see(client, world, world.admin, user_id)).status_code == 404
        refused = await change(client, world, world.admin, user_id, name="X")
        assert refused.status_code == 404
    assert (await see(client, other, world.admin, other.owner.user_id)).status_code == 404


async def test_requests_are_listed_for_the_office(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    body = {"name": "Plumbing", "target_hours": 24}
    category = await client.post(f"{world.url}/categories", headers=world.admin.headers, json=body)
    request = {"id": str(uuid4()), "flat_id": str(world.a101), "title": "Tap"}
    request["category_id"] = category.json()["id"]
    raised = await client.post(f"{world.url}/requests", headers=world.owner.headers, json=request)
    assert raised.status_code == 201, raised.text
    assigned = await client.post(
        f"{world.url}/requests/{request['id']}/assign",
        headers=world.admin.headers,
        json={"version": 1, "role_id": str(world.worker.link_id)},
    )
    assert assigned.json()["worker_user_id"] == str(world.worker.user_id)
    assert assigned.json()["raised_by_user_id"] == str(world.owner.user_id)

    async def parts(viewer: Person, person: Person) -> list[str]:
        page = (await see(client, world, viewer, person.user_id)).json()
        return [f"{r['title']} {r['part']}" for r in page["requests"]]

    assert await parts(world.manager, world.owner) == ["Tap raised"]
    assert await parts(world.manager, world.worker) == ["Tap assigned"]
    assert await parts(world.secretary, world.owner) == ["Tap raised"]
    assert await parts(world.owner, world.worker) == []


async def test_name_and_number_can_be_fixed_until_the_first_login(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    ravi = (await add(client, world, "flat-users", flat_id=str(world.b201), relation="tenant"))[
        "user_id"
    ]
    fixed = await change(client, world, world.manager, ravi, name="Ravi Kumar", phone="98222 22222")
    assert (fixed.json()["name"], fixed.json()["phone"]) == ("Ravi Kumar", "+919822222222")
    taken = await change(client, world, world.manager, ravi, phone=world.owner.phone)
    assert taken.json()["error"]["code"] == "phone_taken"
    for viewer in (world.neighbour, world.secretary, world.worker):
        assert (await change(client, world, viewer, ravi, name="X")).status_code == 403

    await login(client, "+919822222222")
    late = await change(client, world, world.admin, ravi, name="X")
    assert late.json()["error"]["code"] == "person_has_joined"
    assert (await see(client, world, world.admin, ravi)).json()["can_edit"] is False


async def test_a_number_cannot_be_changed_to_take_over_someones_role(
    client: AsyncClient, db: AsyncSession
) -> None:
    """Whoever holds the number logs in as that person."""
    world = await make_world(db)
    boss = (await add(client, world, "society-roles", role="admin"))["user_id"]
    stolen = await change(client, world, world.manager, boss, phone="9822222222")
    assert stolen.json()["error"]["code"] == "not_allowed"
    assert (await change(client, world, world.admin, boss, name="Boss")).status_code == 200

    # The first admin of another society, who has not logged in yet.
    await create_society(db, name="Blue Ridge", admin_name="Isha", admin_phone="9833333333")
    await db.commit()
    isha = await add(
        client, world, "flat-users", phone="9833333333", flat_id=str(world.b201), relation="owner"
    )
    stolen = await change(client, world, world.admin, isha["user_id"], phone="9822222222")
    assert stolen.json()["error"]["code"] == "not_allowed"


async def test_household_help_has_a_page_with_the_gate_code(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    flats = [str(world.a101), str(world.b201)]
    maid = await add(client, world, "daily-help", relation="maid", flat_ids=flats)
    page = (await see(client, world, world.admin, maid["user_id"])).json()
    assert {(f["label"], f["relation"]) for f in page["flats"]} == {
        ("A-101", "maid"),
        ("B-201", "maid"),
    }
    assert page["gate_code"]["code"] == maid["code"]
    own = (await see(client, world, world.owner, maid["user_id"])).json()
    assert ([f["label"] for f in own["flats"]], own["gate_code"]) == (["A-101"], None)
    assert UUID(own["id"])
