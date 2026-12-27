"""The builder's dashboard, and handing a property to its residents."""

from datetime import date, timedelta
from typing import Any

from httpx import AsyncClient, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Membership, Society
from src.shared.models import AuditEvent
from tests.test_billing import make_office
from tests.world import World, login, make_world


async def dashboard(client: AsyncClient, world: World, headers: dict[str, str]) -> Response:
    return await client.get(
        f"/api/organizations/{world.organization_id}/dashboard", headers=headers
    )


async def hand_over(
    client: AsyncClient, world: World, headers: dict[str, str], **changes: Any
) -> Response:
    body = {"admin_phone": world.owner.phone, "admin_name": "Omkar", "confirm_name": "Green Park"}
    return await client.post(f"{world.url}/handover", json=body | changes, headers=headers)


async def test_dashboard_numbers(client: AsyncClient, db: AsyncSession) -> None:
    office = await make_office(client, db)
    world = office.world
    other = await make_world(db, "91111111")
    await office.charge("Maintenance", "per_flat", 100000)
    await office.publish()
    await office.pay(world.a101, 40000)
    old = {"amount_paise": 5000, "due_on": str(date.today() - timedelta(days=40))}
    await office.ok("POST", f"/flats/{world.b201}/opening-balance", old)
    invited = {"phone": "9811111111", "role": "viewer"}
    members = f"/api/organizations/{world.organization_id}/members"
    await client.post(members, headers=world.builder.headers, json=invited)
    viewer = await login(client, "+919811111111")

    for headers in (world.builder.headers, viewer):
        (row,) = (await dashboard(client, world, headers)).json()
        assert row["name"] == "Green Park"
        assert (row["flats"], row["flats_on_app"]) == (3, 3)
        assert (row["due_paise"], row["overdue_flats"]) == (265000, 1)
        assert row["collected_this_month_paise"] == 40000
        assert (row["entries_today"], row["open_requests"], row["overdue_requests"]) == (0, 0, 0)
    for person in (world.admin, world.owner, other.builder):
        assert (await dashboard(client, world, person.headers)).status_code == 404


async def test_handover_moves_control_to_the_residents(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    done = await hand_over(client, world, world.builder.headers)
    assert done.status_code == 204, done.text

    # The builder and their office staff are out; the residents' admin is in.
    for person in (world.builder, world.admin, world.manager):
        assert (await client.get(world.url, headers=person.headers)).status_code == 404
    assert (await dashboard(client, world, world.builder.headers)).json() == []
    staff = await client.get(f"{world.url}/memberships", headers=world.owner.headers)
    assert staff.status_code == 200
    # People who work in the society keep their place.
    for person in (world.secretary, world.worker, world.tenant):
        assert (await client.get(world.url, headers=person.headers)).status_code == 200
    live = select(Membership.role).where(
        Membership.society_id == world.society_id, Membership.status == "active"
    )
    assert sorted(await db.scalars(live)) == ["admin", "guard", "secretary", "worker"]
    society = await db.get(Society, world.society_id)
    assert society is not None and society.organization_id is None and society.handed_over_at
    actions = select(AuditEvent.action).where(AuditEvent.society_id == world.society_id)
    assert "society.handed_over" in set(await db.scalars(actions))
    # The last admin cannot leave the property without one.
    mine = await db.scalar(
        select(Membership.id).where(
            Membership.society_id == world.society_id,
            Membership.role == "admin",
            Membership.status == "active",
        )
    )
    url = f"{world.url}/memberships/{mine}"
    assert (await client.delete(url, headers=world.owner.headers)).status_code == 409


async def test_handover_to_someone_already_admin(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    done = await hand_over(client, world, world.builder.headers, admin_phone=world.admin.phone)
    assert done.status_code == 204, done.text
    assert (await client.get(world.url, headers=world.admin.headers)).status_code == 200


async def test_handover_is_refused(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    for person in (world.admin, world.manager, world.owner):
        assert (await hand_over(client, world, person.headers)).status_code == 403
    for code, changes in (
        ("name_does_not_match", {"confirm_name": "Blue Park"}),
        ("admin_not_joined", {"admin_phone": "9812312312"}),
        ("validation_error", {"admin_phone": "123"}),
    ):
        refused = await hand_over(client, world, world.builder.headers, **changes)
        assert refused.json()["error"]["code"] == code
    assert (await client.get(world.url, headers=world.admin.headers)).status_code == 200
