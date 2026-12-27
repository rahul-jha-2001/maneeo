from datetime import timedelta
from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient, Response
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.notices.models import Notice
from src.notifications.models import Notification
from src.notifications.push import PushMessage, build_fcm_message
from src.shared.models import Job, utc_now
from tests.test_notifications import queue_push
from tests.world import Person, World, make_world


def draft(*blocks: UUID, **extra: Any) -> dict[str, Any]:
    return {
        "id": str(uuid4()),
        "title": "Water off",
        "body": "From 10 to 12 tomorrow.",
        "block_ids": [str(b) for b in blocks],
        **extra,
    }


async def post(client: AsyncClient, world: World, who: Person, body: dict[str, Any]) -> Response:
    return await client.post(f"{world.url}/notices", json=body, headers=who.headers)


async def seen(client: AsyncClient, world: World, who: Person, query: str = "") -> list[str]:
    response = await client.get(f"{world.url}/notices{query}", headers=who.headers)
    assert response.status_code == 200, response.text
    return [n["id"] for n in response.json()["items"]]


async def test_who_may_post(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    other = await make_world(db, "91111111")
    for who in (world.owner, world.worker):
        assert (await post(client, world, who, draft())).status_code == 403
    for blocks in ((), (world.block_b,), (world.block_a, world.block_b)):
        assert (await post(client, world, world.secretary, draft(*blocks))).status_code == 403
    assert (await post(client, world, world.secretary, draft(world.block_a))).status_code == 201
    for who in (world.admin, world.manager):
        assert (await post(client, world, who, draft())).status_code == 201
    assert (await post(client, world, other.admin, draft())).status_code == 404
    assert (await post(client, world, world.admin, draft(other.block_a))).status_code == 404


async def test_a_block_notice_is_for_that_block_only(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    body = draft(world.block_a)
    assert (await post(client, world, world.admin, body)).json()["blocks"] == ["A"]
    everyone = draft()
    await post(client, world, world.admin, everyone)
    both = [everyone["id"], body["id"]]
    for who in (world.owner, world.tenant, world.landlord, world.secretary, world.manager):
        assert await seen(client, world, who) == both
    for who in (world.neighbour, world.worker):
        assert await seen(client, world, who) == [everyone["id"]]
        url = f"{world.url}/notices/{body['id']}"
        assert (await client.get(url, headers=who.headers)).status_code == 404
        assert (await client.post(f"{url}/read", headers=who.headers)).status_code == 404

    told = set(
        await db.scalars(
            select(Notification.user_id).where(
                Notification.link["id"].astext == body["id"], Notification.kind == "notice"
            )
        )
    )
    people = (world.owner, world.tenant, world.landlord, world.secretary)
    assert told == {p.user_id for p in people}


async def test_sending_twice_posts_once(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    body = draft()
    for _ in range(2):
        assert (await post(client, world, world.admin, body)).status_code == 201
    assert await db.scalar(select(func.count()).select_from(Notice)) == 1
    mine = Notification.user_id == world.owner.user_id
    assert await db.scalar(select(func.count()).select_from(Notification).where(mine)) == 1
    assert (await post(client, world, world.manager, body)).status_code == 409


async def test_who_has_not_read_it(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    body = draft(world.block_a)
    await post(client, world, world.secretary, body)
    url = f"{world.url}/notices/{body['id']}"
    assert await seen(client, world, world.owner, "?unread=true") == [body["id"]]
    for _ in range(2):
        assert (await client.post(f"{url}/read", headers=world.owner.headers)).status_code == 204
    assert await seen(client, world, world.owner, "?unread=true") == []
    assert (await client.get(url, headers=world.owner.headers)).json()["is_read"] is True
    await db.execute(update(User).where(User.id == world.tenant.user_id).values(firebase_uid=None))
    await db.commit()
    result = (await client.get(f"{url}/readers", headers=world.secretary.headers)).json()
    assert (result["total"], result["read"]) == (3, 1)
    assert [(r["user_id"], r["name"], r["has_joined"]) for r in result["not_read"]] == [
        (str(world.landlord.user_id), "Lata Landlord", True),
        (str(world.tenant.user_id), "Tarun Tenant", False),
    ]
    assert {r["flat"] for r in result["not_read"]} == {"A-102"}
    assert (await client.get(f"{url}/readers", headers=world.owner.headers)).status_code == 403


async def test_withdrawn_and_expired_notices_disappear(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    late = draft(expires_at=(utc_now() - timedelta(minutes=1)).isoformat())
    assert (await post(client, world, world.admin, late)).status_code == 422
    withdrawn, expired = draft(), draft()
    for body in (withdrawn, expired):
        await post(client, world, world.admin, body)
    url = f"{world.url}/notices/{withdrawn['id']}/withdraw"
    for who in (world.owner, world.secretary):
        assert (await client.post(url, headers=who.headers)).status_code == 403
    assert (await client.post(url, headers=world.manager.headers)).json()["withdrawn_at"]
    past = utc_now() - timedelta(minutes=1)
    await db.execute(update(Notice).where(Notice.id == UUID(expired["id"])).values(expires_at=past))
    await db.commit()
    assert await seen(client, world, world.owner) == []
    assert await seen(client, world, world.secretary) == []
    assert await seen(client, world, world.admin) == [expired["id"], withdrawn["id"]]
    assert await seen(client, world, world.manager, "?unread=true") == []


async def test_a_visitor_goes_ahead_of_an_urgent_notice(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    await post(client, world, world.admin, draft(is_urgent=True))
    jobs = (await db.scalars(select(Job).where(Job.kind == "push"))).all()
    assert jobs and all(j.payload["loud"] and not j.payload["urgent"] for j in jobs)
    urgent = await queue_push(db, world, urgent=True)
    first = await db.scalar(select(Job).order_by(Job.run_after).limit(1))
    assert first is not None and first.payload["notification_id"] == urgent["notification_id"]

    message = build_fcm_message(PushMessage("tok", "T", "B", {}, urgent=False, loud=True))
    assert message.android.notification.channel_id == "urgent_notices"
    assert message.android.ttl is None  # a phone that was off still gets it later
