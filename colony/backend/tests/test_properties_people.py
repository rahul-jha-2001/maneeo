from datetime import datetime, timedelta
from uuid import uuid4
from zoneinfo import ZoneInfo

from httpx import AsyncClient, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Vehicle
from src.shared.models import AuditEvent
from tests.world import Person, World, login, make_world


def _today() -> str:
    return datetime.now(ZoneInfo("Asia/Kolkata")).date().isoformat()


async def _add(
    client: AsyncClient, world: World, by: Person, flat_id: object, **extra: object
) -> Response:
    body = {
        "flat_id": str(flat_id),
        "name": "Ravi",
        "phone": "98111 11111",
        "relation": "family",
        **extra,
    }
    return await client.post(f"{world.url}/occupancies", headers=by.headers, json=body)


async def test_new_person_is_invited_until_first_login(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    response = await _add(client, world, world.manager, world.b201, relation="tenant")
    assert response.status_code == 201, response.text
    data = response.json()
    assert (data["status"], data["phone"], data["starts_on"]) == (
        "invited",
        "+919811111111",
        _today(),
    )
    headers = await login(client, "+919811111111")
    assert (await client.get(world.url, headers=headers)).status_code == 200

    repeated = await _add(client, world, world.manager, world.b201)
    assert repeated.status_code == 409
    assert repeated.json()["error"]["code"] == "already_added"


async def test_person_with_an_account_gets_access_at_once(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    headers = await login(client, "+919811111111")
    assert (await client.get(world.url, headers=headers)).status_code == 404
    response = await _add(client, world, world.admin, world.b201)
    assert response.json()["status"] == "active"
    assert (await client.get(world.url, headers=headers)).status_code == 200


async def test_someone_living_elsewhere_cannot_approve_visitors(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    added = await _add(
        client, world, world.admin, world.b201, lives_here=False, approves_visitors=True
    )
    assert added.json()["approves_visitors"] is False
    url = f"{world.url}/occupancies/{world.tenant.link_id}"
    moved = await client.patch(url, headers=world.admin.headers, json={"lives_here": False})
    assert (moved.json()["lives_here"], moved.json()["approves_visitors"]) == (False, False)
    forced = await client.patch(
        url, headers=world.admin.headers, json={"approves_visitors": True, "name": None}
    )
    assert forced.json()["approves_visitors"] is False
    assert forced.json()["name"] == "Tarun Tenant"
    response = await client.patch(url, headers=world.tenant.headers, json={"sees_bills": True})
    assert response.status_code == 403


async def test_resident_adds_family_to_their_own_flat_only(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    added = await _add(
        client, world, world.tenant, world.a102, sees_bills=True, starts_on="2020-01-01"
    )
    assert added.status_code == 201, added.text
    assert added.json()["sees_bills"] is False
    # A resident cannot reach back to before today through a family member.
    assert added.json()["starts_on"] == _today()

    for by, flat, relation in (
        (world.tenant, world.a101, "family"),
        (world.tenant, uuid4(), "family"),
        (world.tenant, world.a102, "tenant"),
        (world.landlord, world.a102, "family"),
        (world.worker, world.a102, "family"),
    ):
        response = await _add(client, world, by, flat, relation=relation, phone="9822222222")
        assert response.status_code == 403, (relation, response.text)

    family = await login(client, "+919811111111")
    body = {"flat_id": str(world.a102), "name": "Y", "phone": "9833333333", "relation": "family"}
    response = await client.post(f"{world.url}/occupancies", headers=family, json=body)
    assert response.status_code == 403


async def test_ending_a_stay_stops_access_at_once(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"{world.url}/occupancies/{world.tenant.link_id}/end"
    tomorrow = (datetime.fromisoformat(_today()) + timedelta(days=1)).date().isoformat()
    for bad in (tomorrow, "2025-12-31"):
        response = await client.post(url, headers=world.admin.headers, json={"ends_on": bad})
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "invalid_end_date"

    ended = await client.post(url, headers=world.admin.headers, json={})
    assert (ended.json()["status"], ended.json()["ends_on"]) == ("ended", _today())
    flat = f"{world.url}/flats/{world.a102}"
    assert (await client.get(flat, headers=world.tenant.headers)).status_code == 404
    assert (await client.get(world.url, headers=world.tenant.headers)).status_code == 404
    again = await client.post(url, headers=world.admin.headers, json={})
    assert again.json()["error"]["code"] == "already_ended"
    patched = await client.patch(
        f"{world.url}/occupancies/{world.tenant.link_id}",
        headers=world.admin.headers,
        json={"name": "Z"},
    )
    assert patched.status_code == 409


async def test_future_start_date_is_refused(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    response = await _add(client, world, world.admin, world.b201, starts_on="2099-01-01")
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "starts_in_future"


async def test_resident_ends_only_family_they_could_add(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    family = (await _add(client, world, world.tenant, world.a102)).json()

    def url(occupancy_id: object) -> str:
        return f"{world.url}/occupancies/{occupancy_id}/end"

    for person, target, code in (
        (world.tenant, world.landlord.link_id, 403),
        (world.tenant, world.tenant.link_id, 403),
        (world.landlord, family["id"], 403),
        (world.owner, family["id"], 404),
        (world.worker, family["id"], 404),
    ):
        response = await client.post(url(target), headers=person.headers, json={})
        assert response.status_code == code, response.text
    response = await client.post(url(family["id"]), headers=world.tenant.headers, json={})
    assert response.status_code == 200


async def test_vehicle_numbers_are_tidied_and_unique(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"{world.url}/vehicles"
    body = {"flat_id": str(world.a102), "number": "mh 12-ab 1234", "kind": "car"}
    added = await client.post(url, headers=world.tenant.headers, json=body)
    assert added.status_code == 201, added.text
    assert added.json()["number"] == "MH12AB1234"

    repeated = await client.post(
        url, headers=world.admin.headers, json={**body, "number": "MH12AB1234"}
    )
    assert repeated.json()["error"]["code"] == "vehicle_exists"
    bad = await client.post(url, headers=world.admin.headers, json={**body, "number": "- - -"})
    assert bad.status_code == 422
    for person in (world.neighbour, world.worker):
        other = {**body, "number": "MH14XY1"}
        assert (await client.post(url, headers=person.headers, json=other)).status_code == 404

    flat = await client.get(f"{world.url}/flats/{world.a102}", headers=world.landlord.headers)
    assert [v["number"] for v in flat.json()["vehicles"]] == ["MH12AB1234"]

    one = f"{url}/{added.json()['id']}"
    assert (await client.delete(one, headers=world.neighbour.headers)).status_code == 404
    other_world = await make_world(db, "80000000")
    foreign = f"{other_world.url}/vehicles/{added.json()['id']}"
    assert (await client.delete(foreign, headers=other_world.admin.headers)).status_code == 404
    assert (await client.delete(one, headers=world.tenant.headers)).status_code == 204
    assert list(await db.scalars(select(Vehicle))) == []


async def test_changes_are_audited_without_personal_details(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    added = (await _add(client, world, world.admin, world.b201)).json()
    await client.patch(
        f"{world.url}/occupancies/{added['id']}",
        headers=world.admin.headers,
        json={"name": "Secret Name"},
    )
    await client.post(
        f"{world.url}/occupancies/{added['id']}/end", headers=world.admin.headers, json={}
    )
    events = list(await db.scalars(select(AuditEvent).order_by(AuditEvent.created_at)))
    assert [e.action for e in events] == [
        "occupancy.added",
        "occupancy.updated",
        "occupancy.ended",
    ]
    assert events[1].details == {"fields": ["name"]}
    text = str([e.details for e in events])
    assert "9811111111" not in text and "Secret" not in text
