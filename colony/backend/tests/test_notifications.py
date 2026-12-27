"""Inbox and push. Firebase is replaced by a fake: delivery to a real phone is not proven."""

import time
from collections.abc import Iterator
from datetime import timedelta
from typing import Any
from uuid import uuid4

import pytest
from firebase_admin import messaging
from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import PushDevice
from src.notifications import push
from src.notifications.jobs import send_push
from src.notifications.models import Notification
from src.notifications.push import (
    FirebasePushSender,
    PushMessage,
    SendResult,
    build_fcm_message,
    set_push_sender,
)
from src.notifications.service import Message, Text, notify
from src.shared.models import Job, utc_now
from tests.world import World, make_world


class FakeSender:
    def __init__(self) -> None:
        self.sent: list[PushMessage] = []
        self.rejected: set[str] = set()
        self.broken: set[str] = set()

    def send(self, messages: list[PushMessage]) -> SendResult:
        self.sent.extend(messages)
        rejected = [m.token for m in messages if m.token in self.rejected]
        failed = [m for m in messages if m.token in self.broken]
        return SendResult(
            rejected=rejected, sent=len(messages) - len(rejected) - len(failed), failed=len(failed)
        )


@pytest.fixture
def sender() -> Iterator[FakeSender]:
    fake = FakeSender()
    set_push_sender(fake)
    yield fake
    set_push_sender(None)


async def add_phones(db: AsyncSession, world: World, *tokens: str) -> None:
    db.add_all(
        PushDevice(
            user_id=world.owner.user_id,
            installation_id=uuid4(),
            platform="android",
            fcm_token=token,
        )
        for token in tokens
    )
    await db.commit()


async def queue_push(db: AsyncSession, world: World, *, urgent: bool = False) -> dict[str, Any]:
    await notify(
        db,
        society_id=world.society_id,
        user_ids=[world.owner.user_id],
        kind="visitor",
        message=Message(en=Text("At the gate", "Someone is waiting"), hi=Text("a", "b")),
        link={"screen": "visit", "id": uuid4().hex, "count": 2},
        urgent=urgent,
    )
    await db.commit()
    jobs = (await db.scalars(select(Job).order_by(Job.created_at.desc()))).all()
    return jobs[0].payload


async def test_the_inbox_shows_only_my_own_newest_first(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    start = utc_now() - timedelta(days=1)
    for index in range(5):
        db.add(
            Notification(
                user_id=world.owner.user_id,
                society_id=world.society_id,
                kind="k",
                title=f"t{index}",
                body="b",
                link={"screen": "home"},
                created_at=start + timedelta(minutes=index),
            )
        )
    db.add(
        Notification(
            user_id=world.tenant.user_id,
            society_id=world.society_id,
            kind="k",
            title="not yours",
            body="b",
        )
    )
    await db.commit()

    titles: list[str] = []
    params: dict[str, Any] = {"limit": 2}
    while True:
        response = await client.get(
            "/api/me/notifications", params=params, headers=world.owner.headers
        )
        assert response.status_code == 200
        page = response.json()
        titles += [item["title"] for item in page["items"]]
        if page["next_before"] is None:
            break
        params["before"] = page["next_before"]
    assert titles == ["t4", "t3", "t2", "t1", "t0"]


async def test_read_all_clears_only_my_unread_count(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    await notify(
        db,
        society_id=world.society_id,
        user_ids=[world.owner.user_id, world.tenant.user_id],
        kind="k",
        message=Message(en=Text("t", "b"), hi=Text("t", "b")),
        link={},
    )
    await db.commit()

    async def unread(headers: dict[str, str]) -> int:
        response = await client.get("/api/me/notifications/unread", headers=headers)
        return int(response.json()["unread"])

    assert await unread(world.owner.headers) == 1
    done = await client.post("/api/me/notifications/read-all", headers=world.owner.headers)
    assert done.status_code == 204
    assert await unread(world.owner.headers) == 0
    assert await unread(world.tenant.headers) == 1
    page = (await client.get("/api/me/notifications", headers=world.owner.headers)).json()
    assert page["items"][0]["read_at"] is not None


async def test_reading_one_alert_leaves_the_others_and_other_people(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    for title in ("first", "second"):
        await notify(
            db,
            society_id=world.society_id,
            user_ids=[world.owner.user_id],
            kind="k",
            message=Message(en=Text(title, "b"), hi=Text(title, "b")),
            link={},
        )
    await db.commit()
    url = "/api/me/notifications"
    first = (await client.get(url, headers=world.owner.headers)).json()["items"][0]

    async def unread() -> int:
        response = await client.get(f"{url}/unread", headers=world.owner.headers)
        return int(response.json()["unread"])

    other = await client.post(f"{url}/{first['id']}/read", headers=world.tenant.headers)
    assert (other.status_code, await unread()) == (204, 2)
    for _ in range(2):
        mine = await client.post(f"{url}/{first['id']}/read", headers=world.owner.headers)
        assert (mine.status_code, await unread()) == (204, 1)


async def test_the_inbox_needs_a_login(client: AsyncClient) -> None:
    for method, path in (("GET", ""), ("GET", "/unread"), ("POST", "/read-all")):
        response = await client.request(method, f"/api/me/notifications{path}")
        assert response.status_code == 401


async def test_every_phone_of_the_user_gets_the_push_with_string_data(
    db: AsyncSession, sender: FakeSender
) -> None:
    world = await make_world(db)
    await add_phones(db, world, "one", "two")
    payload = await queue_push(db, world)

    await send_push(db, payload)

    assert sorted(m.token for m in sender.sent) == ["one", "two"]
    message = sender.sent[0]
    assert (message.title, message.body, message.urgent) == (
        "At the gate",
        "Someone is waiting",
        False,
    )
    assert message.data["notification_id"] == payload["notification_id"]
    assert (message.data["kind"], message.data["screen"], message.data["count"]) == (
        "visitor",
        "visit",
        "2",
    )
    assert all(isinstance(value, str) for value in message.data.values())


async def test_unregistered_phones_are_forgotten(db: AsyncSession, sender: FakeSender) -> None:
    world = await make_world(db)
    await add_phones(db, world, "old", "new")
    sender.rejected = {"old"}
    await send_push(db, await queue_push(db, world))
    await db.commit()
    assert list(await db.scalars(select(PushDevice.fcm_token))) == ["new"]


async def test_a_push_that_reached_no_phone_is_tried_again(
    db: AsyncSession, sender: FakeSender
) -> None:
    world = await make_world(db)
    await add_phones(db, world, "old", "flaky")
    sender.rejected, sender.broken = {"old"}, {"flaky"}
    payload = await queue_push(db, world)
    with pytest.raises(push.PushFailed):
        await send_push(db, payload)
    await db.rollback()
    assert list(await db.scalars(select(PushDevice.fcm_token))) == ["flaky"]


async def test_a_partly_delivered_push_is_not_repeated(
    db: AsyncSession, sender: FakeSender
) -> None:
    world = await make_world(db)
    await add_phones(db, world, "good", "flaky")
    sender.broken = {"flaky"}
    await send_push(db, await queue_push(db, world))


@pytest.mark.parametrize(
    ("urgent", "age", "expected"), [(True, 121, 0), (True, 110, 1), (False, 3600, 1)]
)
async def test_an_urgent_push_older_than_two_minutes_is_skipped(
    db: AsyncSession, sender: FakeSender, urgent: bool, age: int, expected: int
) -> None:
    world = await make_world(db)
    await add_phones(db, world, "one")
    payload = await queue_push(db, world, urgent=urgent)
    (await db.scalars(select(Notification))).one().created_at = utc_now() - timedelta(seconds=age)
    await db.commit()
    await send_push(db, payload)
    assert len(sender.sent) == expected


async def test_a_push_for_a_removed_notification_does_nothing(
    db: AsyncSession, sender: FakeSender
) -> None:
    await send_push(db, {"notification_id": str(uuid4()), "urgent": False})
    assert sender.sent == []


def test_urgent_messages_use_the_loud_visitor_channel() -> None:
    before = int(time.time())
    message = build_fcm_message(PushMessage("tok", "T", "B", {"kind": "visitor"}, urgent=True))
    assert message.token == "tok"
    assert (message.notification.title, message.notification.body) == ("T", "B")
    assert message.android.priority == "high"
    assert message.android.ttl == timedelta(seconds=60)
    assert message.android.notification.channel_id == "visitors"
    assert message.apns.headers["apns-priority"] == "10"
    assert before + 60 <= int(message.apns.headers["apns-expiration"]) <= before + 62
    assert message.apns.payload.aps.custom_data == {"interruption-level": "time-sensitive"}
    assert str(messaging._MessagingService.encode_message(message)).count("visitors") == 1


def test_normal_messages_use_the_general_channel() -> None:
    message = build_fcm_message(PushMessage("tok", "T", "B", {}, urgent=False))
    assert message.android.notification.channel_id == "general"
    assert (message.android.priority, message.android.ttl, message.apns) == (None, None, None)


def test_only_unregistered_tokens_are_reported_as_rejected(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    class Result:
        def __init__(self, exception: Exception | None) -> None:
            self.exception, self.success = exception, exception is None

    class Batch:
        def __init__(self, messages: list[messaging.Message]) -> None:
            errors: dict[str, Exception | None] = {
                "gone": messaging.UnregisteredError("x"),
                "busy": messaging.QuotaExceededError("x"),
            }
            self.responses = [Result(errors.get(m.token)) for m in messages]

    batches: list[int] = []

    def send_each(messages: list[messaging.Message]) -> Batch:
        batches.append(len(messages))
        return Batch(messages)

    monkeypatch.setattr(push, "ensure_firebase_app", lambda: None)
    monkeypatch.setattr(messaging, "send_each", send_each)
    tokens = ["ok", "gone", "busy"] + [f"t{i}" for i in range(498)]
    result = FirebasePushSender().send(
        [PushMessage(token, "T", "B", {}, urgent=False) for token in tokens]
    )
    assert batches == [500, 1]
    assert result == SendResult(rejected=["gone"], sent=499, failed=1)
