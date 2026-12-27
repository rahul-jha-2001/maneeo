from datetime import date
from uuid import uuid4

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import PushDevice, User
from src.notifications.models import Notification
from src.notifications.service import Message, Text, notify
from src.properties.models import Membership, Occupancy
from src.shared.models import Job
from tests.world import login, make_world


async def test_first_login_creates_an_empty_account(client: AsyncClient) -> None:
    headers = await login(client, "+919811111111")
    me = (await client.get("/api/me", headers=headers)).json()
    assert me["user"]["phone"] == "+919811111111"
    assert me["user"]["name"] == ""
    assert me["organizations"] == me["societies"] == []


async def test_login_twice_keeps_one_account(client: AsyncClient, db: AsyncSession) -> None:
    await login(client, "+919811111111")
    await login(client, "+919811111111")
    assert await db.scalar(select(func.count()).select_from(User)) == 1


async def test_missing_or_bad_token_is_refused(client: AsyncClient) -> None:
    assert (await client.get("/api/me")).status_code == 401
    bad = await client.get("/api/me", headers={"Authorization": "Bearer invalid"})
    assert bad.status_code == 401


async def test_login_accepts_invites_for_that_phone_only(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    phone = "+919822222222"
    db.add_all(
        [
            Membership(
                society_id=world.society_id,
                name="Ravi",
                phone=phone,
                role="worker",
                status="invited",
            ),
            Occupancy(
                society_id=world.society_id,
                flat_id=world.b201,
                name="Ravi",
                phone=phone,
                relation="tenant",
                lives_here=True,
                approves_visitors=True,
                sees_bills=False,
                status="invited",
                starts_on=date(2026, 1, 1),
            ),
        ]
    )
    await db.commit()

    other = (await client.get("/api/me", headers=await login(client, "+919833333333"))).json()
    assert other["societies"] == []

    me = (await client.get("/api/me", headers=await login(client, phone))).json()
    assert me["user"]["name"] == "Ravi"
    (society,) = me["societies"]
    assert [r["role"] for r in society["roles"]] == ["worker"]
    assert [f["label"] for f in society["flats"]] == ["B-201"]


async def test_builder_sees_every_society_without_a_role_in_it(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    me = (await client.get("/api/me", headers=world.builder.headers)).json()
    assert [o["role"] for o in me["organizations"]] == ["owner"]
    assert [(s["name"], s["roles"], s["flats"]) for s in me["societies"]] == [
        ("Green Park", [], [])
    ]


async def test_a_push_phone_moves_to_the_last_login(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    url = f"/api/me/push-devices/{uuid4()}"
    body = {"platform": "android", "fcm_token": "t1"}
    for person in (world.owner, world.tenant, world.tenant):
        assert (await client.put(url, headers=person.headers, json=body)).status_code == 204
    assert list(await db.scalars(select(PushDevice.user_id))) == [world.tenant.user_id]


async def test_delete_account_removes_details_and_access(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    assert (await client.delete("/api/me", headers=world.owner.headers)).status_code == 204
    assert (await client.get("/api/me", headers=world.owner.headers)).status_code == 401
    occupancy = await db.get_one(Occupancy, world.owner.link_id)
    assert (occupancy.status, occupancy.phone, occupancy.name) == ("ended", None, "Deleted user")


async def test_the_last_builder_owner_cannot_delete_the_account(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    response = await client.delete("/api/me", headers=world.builder.headers)
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "last_owner"


async def test_notify_saves_the_inbox_in_the_users_language(db: AsyncSession) -> None:
    world = await make_world(db)
    (await db.get_one(User, world.tenant.user_id)).language = "hi"
    await notify(
        db,
        society_id=world.society_id,
        user_ids=[world.owner.user_id, world.tenant.user_id],
        kind="test",
        message=Message(en=Text("Hello", "Body"), hi=Text("नमस्ते", "संदेश")),
        link={"screen": "home"},
    )
    await db.commit()
    titles = {
        row.user_id: row.title
        for row in await db.execute(select(Notification.user_id, Notification.title))
    }
    assert titles == {world.owner.user_id: "Hello", world.tenant.user_id: "नमस्ते"}
    assert await db.scalar(select(func.count()).select_from(Job)) == 2
