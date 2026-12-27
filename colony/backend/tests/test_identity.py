from uuid import uuid4

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import PushDevice, User
from src.notifications.models import Notification
from src.notifications.service import Message, Text, notify
from src.properties.models import FlatUser, SocietyRole
from src.shared.models import Job
from tests.world import STARTED, login, make_world


async def test_first_login_creates_an_empty_account(client: AsyncClient) -> None:
    headers = await login(client, "+919811111111")
    me = (await client.get("/api/me", headers=headers)).json()
    assert me["user"]["phone"] == "+919811111111"
    assert me["user"]["name"] == ""
    assert me["societies"] == []


async def test_login_twice_keeps_one_account(client: AsyncClient, db: AsyncSession) -> None:
    await login(client, "+919811111111")
    await login(client, "+919811111111")
    assert await db.scalar(select(func.count()).select_from(User)) == 1


async def test_missing_or_bad_token_is_refused(client: AsyncClient) -> None:
    assert (await client.get("/api/me")).status_code == 401
    bad = await client.get("/api/me", headers={"Authorization": "Bearer invalid"})
    assert bad.status_code == 401


async def test_login_claims_the_person_added_with_that_phone(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    phone = "+919822222222"
    ravi = User(id=uuid4(), phone=phone, display_name="Ravi")
    db.add(ravi)
    await db.flush()
    link = {"society_id": world.society_id, "user_id": ravi.id, "starts_on": STARTED}
    home = {"lives_here": True, "approves_visitors": True, "sees_bills": False}
    work = dict.fromkeys(home, False)
    db.add_all(
        [
            SocietyRole(**link, role="worker"),
            FlatUser(**link, **home, flat_id=world.b201, relation="tenant", pays_bills=False),
            # Working in a flat gives no access to it.
            FlatUser(**link, **work, flat_id=world.a101, relation="driver", pays_bills=False),
        ]
    )
    await db.commit()

    other = (await client.get("/api/me", headers=await login(client, "+919833333333"))).json()
    assert other["societies"] == []

    headers = await login(client, phone)
    me = (await client.get("/api/me", headers=headers)).json()
    assert (me["user"]["id"], me["user"]["name"]) == (str(ravi.id), "Ravi")
    (society,) = me["societies"]
    assert [(r["role"], r["permissions"]) for r in society["roles"]] == [("worker", [])]
    assert [f["label"] for f in society["flats"]] == ["B-201"]
    flat = await client.get(f"{world.url}/flats/{world.a101}", headers=headers)
    assert flat.status_code == 404


async def test_household_help_who_logs_in_sees_no_society(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    body = {"name": "Meena", "phone": "9822222222", "relation": "maid"}
    added = await client.post(
        f"{world.url}/daily-help",
        json={**body, "flat_ids": [str(world.a101)]},
        headers=world.admin.headers,
    )
    assert added.status_code == 201, added.text
    headers = await login(client, "+919822222222")
    assert (await client.get("/api/me", headers=headers)).json()["societies"] == []
    assert (await client.get(world.url, headers=headers)).status_code == 404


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
    flat_user = await db.get_one(FlatUser, world.owner.link_id)
    user = await db.get_one(User, world.owner.user_id)
    assert flat_user.status == "ended"
    assert (user.phone, user.display_name, user.has_joined) == (None, "Deleted user", False)


async def test_the_last_admin_cannot_delete_the_account(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    response = await client.delete("/api/me", headers=world.admin.headers)
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "last_admin"


async def test_notify_saves_the_inbox_in_the_users_language(db: AsyncSession) -> None:
    world = await make_world(db)
    (await db.get_one(User, world.tenant.user_id)).language = "hi"
    never_joined = User(id=uuid4(), display_name="Ramesh")
    db.add(never_joined)
    await notify(
        db,
        society_id=world.society_id,
        user_ids=[world.owner.user_id, world.tenant.user_id, never_joined.id],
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
