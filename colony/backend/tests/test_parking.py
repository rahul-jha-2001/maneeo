from typing import Any

from httpx import AsyncClient, Response
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import SocietyRole
from tests.world import Person, World, make_world


async def call(
    client: AsyncClient,
    world: World,
    method: str,
    path: str = "",
    body: Any = None,
    who: Person | None = None,
) -> Response:
    headers = (who or world.admin).headers
    url = f"{world.url}/parking-slots{path}"
    return await client.request(method, url, json=body, headers=headers)


async def test_slots_are_given_freed_and_shown(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    for number, kind in (("p10", "car"), (" p2 ", "any")):
        body = {"number": number, "kind": kind}
        assert (await call(client, world, "POST", body=body)).status_code == 201
    listed = (await call(client, world, "GET")).json()
    assert [(s["number"], s["flat"]) for s in listed] == [("P2", None), ("P10", None)]
    two, ten = (s["id"] for s in listed)
    again = await call(client, world, "POST", body={"number": "P2", "kind": "car"})
    assert again.json()["error"]["code"] == "slot_exists"
    clash = await call(client, world, "PATCH", f"/{ten}", {"number": "p2"})
    assert clash.json()["error"]["code"] == "slot_exists"

    given = await call(client, world, "PATCH", f"/{two}", {"flat_id": str(world.a101)})
    assert given.json()["flat"] == {"id": str(world.a101), "label": "A-101"}
    flat_url = f"{world.url}/flats/{world.a101}"
    for who in (world.admin, world.owner):
        flat = (await client.get(flat_url, headers=who.headers)).json()
        assert [s["number"] for s in flat["parking"]] == ["P2"]
    assert (await client.get(flat_url, headers=world.neighbour.headers)).status_code == 404

    # Other changes leave the flat alone; null frees it.
    kept = await call(client, world, "PATCH", f"/{two}", {"kind": "car"})
    assert kept.json()["flat"] is not None
    free = await call(client, world, "PATCH", f"/{two}", {"flat_id": None})
    assert free.json()["flat"] is None

    await call(client, world, "PATCH", f"/{two}", {"flat_id": str(world.a101)})
    off = await call(client, world, "PATCH", f"/{two}", {"is_active": False})
    assert (off.json()["is_active"], off.json()["flat"]) == (False, None)
    refused = await call(client, world, "PATCH", f"/{two}", {"flat_id": str(world.a101)})
    assert refused.json()["error"]["code"] == "slot_inactive"
    back = {"is_active": True, "flat_id": str(world.a102)}
    assert (await call(client, world, "PATCH", f"/{two}", back)).json()["flat"]["label"] == "A-102"


async def test_the_slot_stays_when_the_flat_changes_hands(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    body = {"number": "P1", "kind": "car", "flat_id": str(world.a101)}
    await call(client, world, "POST", body=body)
    ended = await client.post(
        f"{world.url}/flat-users/{world.owner.link_id}/end", json={}, headers=world.admin.headers
    )
    assert ended.status_code == 200, ended.text
    assert (await call(client, world, "GET")).json()[0]["flat"]["label"] == "A-101"


async def test_who_may_use_parking(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    other = await make_world(db, "91111111")
    body = {"number": "P1", "kind": "car"}
    made = await call(client, world, "POST", body=body, who=world.manager)
    assert made.status_code == 201
    slot = made.json()["id"]
    assert (await call(client, world, "GET", who=world.manager)).status_code == 200
    for who in (world.worker, world.owner, world.secretary):
        assert (await call(client, world, "GET", who=who)).status_code == 403
        assert (await call(client, world, "POST", body=body, who=who)).status_code == 403
    await db.execute(
        update(SocietyRole).where(SocietyRole.id == world.manager.link_id).values(role="accountant")
    )
    await db.commit()
    assert (await call(client, world, "GET", who=world.manager)).status_code == 200
    refused = await call(client, world, "PATCH", f"/{slot}", {"kind": "any"}, world.manager)
    assert refused.status_code == 403

    # Another society's slot and flat do not exist here.
    assert (await call(client, other, "PATCH", f"/{slot}", {"kind": "any"})).status_code == 404
    assert (await call(client, other, "GET")).json() == []
    for request in (
        call(client, world, "PATCH", f"/{slot}", {"flat_id": str(other.a101)}),
        call(client, world, "POST", body={**body, "number": "P9", "flat_id": str(other.a101)}),
    ):
        assert (await request).json()["error"]["code"] == "flat_not_found"
