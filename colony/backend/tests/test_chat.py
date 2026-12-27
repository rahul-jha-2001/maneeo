import asyncio
from collections.abc import Iterator
from datetime import timedelta
from typing import Any
from uuid import UUID, uuid4

import pytest
from httpx import AsyncClient, Response
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.chat.jobs import send_chat_push
from src.chat.members import member_user_ids
from src.chat.models import ChatChannel, ChatMessage
from src.identity.models import PushDevice, User
from src.notifications.push import set_push_sender
from src.properties.models import Occupancy
from src.shared.models import Job, utc_now
from tests.test_notifications import FakeSender
from tests.test_requests import add_category
from tests.world import Person, World, make_world


@pytest.fixture
def pushes() -> Iterator[FakeSender]:
    fake = FakeSender()
    set_push_sender(fake)
    yield fake
    set_push_sender(None)


class Chat:
    def __init__(self, client: AsyncClient, world: World) -> None:
        self.client, self.world, self.url = client, world, f"{world.url}/chat"

    async def groups(self, who: Person) -> dict[str, dict[str, Any]]:
        response = await self.client.get(f"{self.url}/channels", headers=who.headers)
        assert response.status_code == 200, response.text
        return {c["block"] or c["kind"]: c for c in response.json()}

    async def id_of(self, name: str) -> str:
        return str((await self.groups(self.world.admin))[name]["id"])

    async def say(self, who: Person, channel: str, text: str = "Hello", **extra: Any) -> Response:
        body = {"id": str(uuid4()), "body": text, **extra}
        return await self.client.post(
            f"{self.url}/channels/{channel}/messages", json=body, headers=who.headers
        )

    async def read(self, who: Person, channel: str, query: str = "") -> list[dict[str, Any]]:
        response = await self.client.get(
            f"{self.url}/channels/{channel}/messages{query}", headers=who.headers
        )
        assert response.status_code == 200, response.text
        items: list[dict[str, Any]] = response.json()["items"]
        return items

    async def act(self, who: Person, path: str, body: Any = None, method: str = "POST") -> int:
        response = await self.client.request(
            method, f"{self.url}{path}", json=body, headers=who.headers
        )
        return response.status_code


@pytest.fixture
async def chat(client: AsyncClient, db: AsyncSession) -> Chat:
    return Chat(client, await make_world(db))


async def test_groups_follow_from_flats_and_roles(chat: Chat, db: AsyncSession) -> None:
    w = chat.world
    everything = {"society", "A", "B", "secretaries", "staff"}
    expected: list[tuple[Person, set[str]]] = [
        (w.builder, everything),
        (w.admin, everything),
        (w.manager, everything),
        (w.secretary, {"society", "A", "secretaries"}),
        (w.worker, {"society", "staff"}),
        (w.owner, {"society", "A"}),
        (w.landlord, {"society", "A"}),
        (w.tenant, {"society", "A"}),
        (w.neighbour, {"society", "B"}),
    ]
    seen: dict[str, set[UUID]] = {name: set() for name in everything}
    for person, names in expected:
        assert set(await chat.groups(person)) == names, person.phone
        for name in names:
            seen[name].add(person.user_id)
    # Pushes work out the same people the other way round; the builder's owner gets none.
    for name in everything:
        channel = await db.get_one(ChatChannel, UUID(await chat.id_of(name)))
        assert await member_user_ids(db, channel) == seen[name] - {w.builder.user_id}, name


async def test_outsiders_get_nothing(chat: Chat, db: AsyncSession) -> None:
    w = chat.world
    other = await make_world(db, "91111111")
    block_a = await chat.id_of("A")
    message = (await chat.say(w.owner, block_a)).json()["id"]
    for who in (w.neighbour, w.worker, other.admin):
        assert (await chat.say(who, block_a)).status_code == 404
        for path, body in (
            (f"/messages/{message}/report", {"reason": "x"}),
            (f"/messages/{message}/remove", None),
            (f"/channels/{block_a}/read", {"seq": 1}),
        ):
            assert await chat.act(who, path, body) == 404
    foreign = Chat(chat.client, other)
    response = await chat.client.get(
        f"{foreign.url}/channels/{block_a}/messages", headers=other.admin.headers
    )
    assert response.status_code == 404
    for path in (f"/messages/{message}/remove", f"/reports/{message}/resolve"):
        assert await foreign.act(other.admin, path, {"resolution": "removed"}) == 404


async def test_a_new_tenant_does_not_see_old_talk(chat: Chat, db: AsyncSession) -> None:
    w = chat.world
    block_a = await chat.id_of("A")
    old = (await chat.say(w.owner, block_a, "About the last tenant")).json()["id"]
    await db.execute(
        update(ChatMessage)
        .where(ChatMessage.id == UUID(old))
        .values(created_at=utc_now() - timedelta(days=3))
    )
    await db.execute(
        update(Occupancy)
        .where(Occupancy.id == w.tenant.link_id)
        .values(starts_on=(utc_now() - timedelta(days=2)).date())
    )
    await db.commit()
    assert (await chat.groups(w.tenant))["A"]["last_text"] is None
    assert (await chat.groups(w.tenant))["A"]["unread"] == 0
    await chat.say(w.owner, block_a, "Welcome", reply_to_id=old)
    (seen,) = await chat.read(w.tenant, block_a)
    assert seen["body"] == "Welcome" and seen["reply_to"] is None
    assert len(await chat.read(w.owner, block_a)) == 2
    assert await chat.act(w.tenant, f"/messages/{old}/report", {"reason": "x"}) == 404


async def test_posting_twice_or_together_keeps_one_row_each(chat: Chat) -> None:
    w = chat.world
    society = await chat.id_of("society")
    same = str(uuid4())
    replies = await asyncio.gather(
        *(chat.say(w.owner, society, "Once", id=same) for _ in range(3)),
        *(chat.say(w.tenant, society, str(n)) for n in range(4)),
    )
    assert [r.status_code for r in replies] == [201] * 7
    items = await chat.read(w.admin, society)
    assert [m["seq"] for m in items] == [1, 2, 3, 4, 5]
    assert (await chat.say(w.tenant, society, "Mine", id=same)).status_code == 409


async def test_paging_goes_up(chat: Chat) -> None:
    society = await chat.id_of("society")
    for n in range(5):
        await chat.say(chat.world.owner, society, str(n))
    url = f"{chat.url}/channels/{society}/messages"
    headers = chat.world.tenant.headers
    first = (await chat.client.get(f"{url}?limit=2", headers=headers)).json()
    assert [m["body"] for m in first["items"]] == ["3", "4"]
    rest = (await chat.client.get(f"{url}?limit=3&before={first['older']}", headers=headers)).json()
    assert [m["body"] for m in rest["items"]] == ["0", "1", "2"] and rest["older"] is None


async def test_unread_counts(chat: Chat) -> None:
    w = chat.world
    society = await chat.id_of("society")
    for _ in range(3):
        await chat.say(w.owner, society)
    assert (await chat.groups(w.owner))["society"]["unread"] == 0
    assert (await chat.groups(w.tenant))["society"]["unread"] == 3
    for seq, left in ((2, 1), (1, 1), (99, 0)):  # never goes back, never past the end
        assert await chat.act(w.tenant, f"/channels/{society}/read", {"seq": seq}) == 204
        assert (await chat.groups(w.tenant))["society"]["unread"] == left
    await chat.say(w.owner, society)
    assert (await chat.groups(w.tenant))["society"]["unread"] == 1


async def test_moderating(chat: Chat) -> None:
    w = chat.world
    block_a, society = await chat.id_of("A"), await chat.id_of("society")
    silence = f"/channels/{block_a}/members/{w.owner.user_id}/silence"
    assert await chat.act(w.tenant, silence, {"hours": 24}, "PUT") == 403
    assert await chat.act(w.secretary, silence, {"hours": 24}, "PUT") == 204
    refused = await chat.say(w.owner, block_a)
    assert (refused.status_code, refused.json()["error"]["code"]) == (403, "silenced")
    assert (await chat.groups(w.owner))["A"]["can_post"] is False
    assert (await chat.say(w.owner, society)).status_code == 201
    assert await chat.act(w.secretary, silence, {"hours": 0}, "PUT") == 204
    assert (await chat.say(w.owner, block_a)).status_code == 201

    rule = {"who_can_post": "moderators"}
    assert await chat.act(w.secretary, f"/channels/{society}", rule, "PATCH") == 403
    assert await chat.act(w.admin, f"/channels/{society}", rule, "PATCH") == 204
    assert (await chat.say(w.owner, society)).status_code == 403
    assert (await chat.say(w.manager, society)).status_code == 201


async def test_removing_and_reporting(chat: Chat) -> None:
    w = chat.world
    block_a = await chat.id_of("A")
    bad = (await chat.say(w.owner, block_a, "Bad words")).json()["id"]
    fine = (await chat.say(w.owner, block_a, "Fine words")).json()["id"]
    await chat.say(w.tenant, block_a, "Please stop", reply_to_id=bad)
    assert await chat.act(w.owner, f"/messages/{bad}/report", {"reason": "x"}) == 422
    for message in (bad, bad, fine):
        assert await chat.act(w.tenant, f"/messages/{message}/report", {"reason": "Rude"}) == 204
    assert await chat.act(w.tenant, "/reports", method="GET") == 403
    listed = await chat.client.get(f"{chat.url}/reports", headers=w.secretary.headers)
    assert [(r["body"], r["reasons"]) for r in listed.json()] == [
        ("Bad words", ["Rude"]),
        ("Fine words", ["Rude"]),
    ]
    assert await chat.act(w.tenant, f"/messages/{bad}/remove") == 403
    resolve = f"/reports/{bad}/resolve"
    assert await chat.act(w.owner, f"/reports/{fine}/resolve", {"resolution": "kept"}) == 403
    assert await chat.act(w.secretary, resolve, {"resolution": "removed"}) == 204
    assert await chat.act(w.manager, f"/reports/{fine}/resolve", {"resolution": "kept"}) == 204
    left = await chat.client.get(f"{chat.url}/reports", headers=w.admin.headers)
    assert left.json() == []
    first, second, third = await chat.read(w.tenant, block_a)
    assert (first["is_removed"], first["body"]) == (True, None)
    assert second["body"] == "Fine words"
    assert third["reply_to"]["text"] is None
    assert await chat.act(w.owner, f"/messages/{fine}/remove") == 204


async def test_blocking_hides_only_for_me(chat: Chat) -> None:
    w = chat.world
    society = await chat.id_of("society")
    await chat.say(w.owner, society, "Hello")
    block = {"user_id": str(w.owner.user_id)}
    assert await chat.act(w.tenant, "/blocked-users", {"user_id": str(uuid4())}) == 404
    assert await chat.act(w.tenant, "/blocked-users", block) == 204
    (hidden,) = await chat.read(w.tenant, society)
    assert (hidden["is_hidden"], hidden["body"]) == (True, None)
    group = (await chat.groups(w.tenant))["society"]
    assert (group["unread"], group["last_text"]) == (0, None)
    assert (await chat.read(w.neighbour, society))[0]["body"] == "Hello"
    mine = await chat.client.get("/api/me/blocked-users", headers=w.tenant.headers)
    assert [b["name"] for b in mine.json()] == ["Omkar Owner"]
    undo = await chat.client.delete(
        f"/api/me/blocked-users/{w.owner.user_id}", headers=w.tenant.headers
    )
    assert undo.status_code == 204
    assert (await chat.read(w.tenant, society))[0]["body"] == "Hello"


async def test_a_message_becomes_a_request(chat: Chat, db: AsyncSession) -> None:
    w = chat.world
    block_a = await chat.id_of("A")
    category = await add_category(db, w)
    message = (await chat.say(w.owner, block_a, "Lift is stuck")).json()["id"]
    requests = []
    for who in (w.tenant, w.admin):
        body = {
            "id": str(uuid4()),
            "location_note": "Lift",
            "category_id": str(category),
            "title": "Lift is stuck",
        }
        made = await chat.client.post(f"{w.url}/requests", json=body, headers=who.headers)
        assert made.status_code == 201, made.text
        requests.append(made.json())
    path = f"/messages/{message}/request"
    assert await chat.act(w.tenant, path, {"request_id": requests[1]["id"]}) == 404
    for _ in range(2):
        assert await chat.act(w.tenant, path, {"request_id": requests[0]["id"]}) == 204
    assert await chat.act(w.admin, path, {"request_id": requests[1]["id"]}) == 409
    assert (await chat.read(w.owner, block_a))[0]["request_number"] == requests[0]["number"]


async def test_too_many_messages_are_slowed(chat: Chat) -> None:
    society = await chat.id_of("society")
    codes = [(await chat.say(chat.world.owner, society)).status_code for _ in range(21)]
    assert codes == [201] * 20 + [429]
    empty = {"id": str(uuid4())}
    path = f"/channels/{society}/messages"
    assert await chat.act(chat.world.tenant, path, empty) == 422


async def test_one_push_for_a_burst(chat: Chat, db: AsyncSession, pushes: FakeSender) -> None:
    w = chat.world
    for person in (w.owner, w.tenant, w.landlord, w.secretary, w.manager, w.neighbour):
        db.add(
            PushDevice(
                user_id=person.user_id,
                installation_id=uuid4(),
                platform="android",
                fcm_token=person.phone,
            )
        )
    await db.execute(update(User).where(User.id == w.tenant.user_id).values(language="hi"))
    await db.commit()
    block_a = await chat.id_of("A")
    for text in ("One", "Two"):
        assert (await chat.say(w.owner, block_a, text)).status_code == 201
    mute = f"/channels/{block_a}/mute"
    assert await chat.act(w.landlord, mute, {"is_muted": True}, "PUT") == 204
    assert await chat.act(w.manager, f"/channels/{block_a}/read", {"seq": 2}) == 204
    jobs = (await db.scalars(select(Job).where(Job.kind == "chat_push"))).all()
    assert len(jobs) == 2
    for job in jobs:
        await send_chat_push(db, job.payload)
    assert {(m.token, m.title, m.body) for m in pushes.sent} == {
        (w.tenant.phone, "ब्लॉक A", "Omkar Owner: Two"),
        (w.secretary.phone, "Block A", "Omkar Owner: Two"),
    }
    assert {m.tag for m in pushes.sent} == {block_a}
