from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from tests.world import login, make_world


async def test_blocks_are_added_by_the_office(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"{world.url}/blocks"
    body = {"name": "C", "sort_order": 0}
    assert (await client.post(url, headers=world.owner.headers, json=body)).status_code == 403
    assert (await client.post(url, headers=world.manager.headers, json=body)).status_code == 201
    repeated = await client.post(url, headers=world.manager.headers, json=body)
    assert repeated.status_code == 409
    assert repeated.json()["error"]["code"] == "block_exists"
    listed = await client.get(url, headers=world.owner.headers)
    assert [b["name"] for b in listed.json()] == ["C", "A", "B"]


async def test_flats_sort_by_block_then_number_naturally(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{world.url}/flats"
    for number in ("10", "2", "2A"):
        body = {"block_id": str(world.block_a), "number": number}
        assert (await client.post(url, headers=world.admin.headers, json=body)).status_code == 201
    listed = (await client.get(url, headers=world.admin.headers)).json()
    assert [f["label"] for f in listed] == ["A-2", "A-2A", "A-10", "A-101", "A-102", "B-201"]

    in_b = await client.get(f"{url}?block_id={world.block_b}", headers=world.admin.headers)
    assert [f["label"] for f in in_b.json()] == ["B-201"]


async def test_flat_search_matches_label_or_a_resident(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{world.url}/flats"

    async def search(q: str) -> list[tuple[str, list[str]]]:
        response = await client.get(url, params={"q": q}, headers=world.admin.headers)
        return [(f["label"], [p["name"] for p in f["residents"]]) for f in response.json()]

    assert await search("b-2") == [("B-201", ["Neha Neighbour"])]
    assert await search("tarun") == [("A-102", ["Tarun Tenant"])]
    # The landlord lives elsewhere, so is not a resident of the flat.
    assert await search("lata") == []
    # A secretary gets the flats of their own block.
    own = (await client.get(url, headers=world.secretary.headers)).json()
    assert [f["label"] for f in own] == ["A-101", "A-102"]
    assert (await client.get(url, headers=world.worker.headers)).status_code == 403


async def test_flat_is_created_and_changed_without_clashes(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{world.url}/flats"
    body = {"block_id": str(world.block_a), "number": "101"}
    clash = await client.post(url, headers=world.admin.headers, json=body)
    assert clash.status_code == 409
    assert clash.json()["error"]["code"] == "flat_exists"
    renamed = await client.patch(
        f"{url}/{world.a102}", headers=world.admin.headers, json={"number": "101"}
    )
    assert renamed.status_code == 409

    changed = await client.patch(
        f"{url}/{world.a102}",
        headers=world.manager.headers,
        json={"area_sqft": 900, "floor": 1, "is_active": False, "number": None},
    )
    assert changed.status_code == 200, changed.text
    data = changed.json()
    assert (data["label"], data["area_sqft"], data["floor"], data["is_active"]) == (
        "A-102",
        900,
        1,
        False,
    )
    assert data["residents"] == [{"id": str(world.tenant.user_id), "name": "Tarun Tenant"}]
    response = await client.patch(f"{url}/{world.a102}", headers=world.tenant.headers, json={})
    assert response.status_code == 403


async def test_flat_detail_is_for_the_office_and_the_flat(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    url = f"{world.url}/flats/{world.a102}"
    ended = await client.post(
        f"{world.url}/flat-users/{world.tenant.link_id}/end",
        headers=world.admin.headers,
        json={},
    )
    assert ended.status_code == 200
    office = (await client.get(url, headers=world.manager.headers)).json()
    assert [p["name"] for p in office["people"]] == ["Lata Landlord", "Tarun Tenant"]
    landlord = (await client.get(url, headers=world.landlord.headers)).json()
    assert [p["name"] for p in landlord["people"]] == ["Lata Landlord"]
    assert (await client.get(url, headers=world.secretary.headers)).status_code == 200
    other_block = f"{world.url}/flats/{world.b201}"
    assert (await client.get(other_block, headers=world.secretary.headers)).status_code == 404
    for person in (world.tenant, world.neighbour, world.worker):
        assert (await client.get(url, headers=person.headers)).status_code == 404


async def test_another_societys_ids_are_not_found(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    other = await make_world(db, "80000000")
    admin = world.admin.headers

    for method, path, body in (
        ("POST", "flats", {"block_id": str(other.block_a), "number": "9"}),
        ("GET", f"flats/{other.a101}", None),
        ("PATCH", f"flats/{other.a101}", {"number": "9"}),
        (
            "POST",
            "flat-users",
            {"flat_id": str(other.a101), "name": "X", "phone": "9811111111", "relation": "owner"},
        ),
        ("PATCH", f"flat-users/{other.owner.link_id}", {"sees_bills": True}),
        ("POST", f"flat-users/{other.owner.link_id}/end", {}),
        ("POST", "vehicles", {"flat_id": str(other.a101), "number": "MH12AB1", "kind": "car"}),
        (
            "POST",
            "society-roles",
            {
                "name": "X",
                "phone": "9811111111",
                "role": "secretary",
                "block_id": str(other.block_a),
            },
        ),
        ("DELETE", f"society-roles/{other.worker.link_id}", None),
        ("PUT", f"society-roles/{other.guard_role_id}/pin", {"pin": "123456"}),
    ):
        response = await client.request(method, f"{world.url}/{path}", headers=admin, json=body)
        assert response.status_code == 404, (method, path, response.text)

    for path in ("flats", "blocks", "society-roles", "imports/template"):
        response = await client.get(f"{other.url}/{path}", headers=admin)
        assert response.status_code == 404


async def test_a_society_can_have_no_blocks(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"{world.url}/flats"
    body = {"number": "12"}
    added = await client.post(url, headers=world.admin.headers, json=body)
    assert (added.status_code, added.json()["label"]) == (201, "12")
    again = await client.post(url, headers=world.admin.headers, json=body)
    assert again.json()["error"]["code"] == "flat_exists"
    listed = (await client.get(url, headers=world.admin.headers)).json()
    assert [f["label"] for f in listed] == ["12", "A-101", "A-102", "B-201"]
    person = {"name": "Ravi", "phone": "9811111111", "relation": "owner"}
    person["flat_id"] = added.json()["id"]
    home = await client.post(f"{world.url}/flat-users", headers=world.admin.headers, json=person)
    assert home.status_code == 201, home.text
    ravi = await login(client, "+919811111111")
    me = (await client.get("/api/me", headers=ravi)).json()
    assert me["societies"][0]["flats"][0]["label"] == "12"
    for path in ("notices", "chat/channels", "visits", "requests?view=mine"):
        response = await client.get(f"{world.url}/{path}", headers=ravi)
        assert response.status_code == 200, (path, response.text)
