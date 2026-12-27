import asyncio
from collections.abc import Collection
from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta
from typing import Any
from uuid import UUID, uuid4

import pytest
import pytest_asyncio
from httpx import AsyncClient, Response
from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.files.models import StoredFile
from src.identity.models import User
from src.notifications.models import Notification
from src.properties.models import FlatUser, SocietyCounter, SocietyRole
from src.requests.models import ServiceCategory, ServiceRequest, ServiceRequestEvent
from src.shared.errors import Unprocessable
from src.shared.jobs import PERIODIC_HANDLERS
from tests.world import STARTED, Person, World, login, make_world


@dataclass
class Setup:
    client: AsyncClient
    db: AsyncSession
    world: World
    category_id: UUID

    async def get(self, person: Person, path: str) -> Response:
        return await self.client.get(self.world.url + path, headers=person.headers)

    async def post(self, person: Person, path: str, body: dict[str, Any]) -> Response:
        return await self.client.post(self.world.url + path, headers=person.headers, json=body)

    def body(self, **extra: Any) -> dict[str, Any]:
        return {
            "id": str(uuid4()),
            "flat_id": str(self.world.a101),
            "category_id": str(self.category_id),
            "title": "Tap is leaking",
            **extra,
        }

    async def raise_(self, person: Person | None = None, **extra: Any) -> dict[str, Any]:
        response = await self.post(person or self.world.owner, "/requests", self.body(**extra))
        assert response.status_code == 201, response.text
        return dict(response.json())

    async def assign(
        self, request: dict[str, Any], worker: UUID | None = None, person: Person | None = None
    ) -> Response:
        return await self.post(
            person or self.world.admin,
            f"/requests/{request['id']}/assign",
            {
                "version": request["version"],
                "role_id": str(worker or self.world.worker.link_id),
            },
        )

    async def status(
        self, request: dict[str, Any], person: Person, status: str, **extra: Any
    ) -> Response:
        return await self.post(
            person,
            f"/requests/{request['id']}/status",
            {"version": request["version"], "status": status, **extra},
        )

    async def comment(
        self, request: dict[str, Any], person: Person, **extra: Any
    ) -> dict[str, Any]:
        response = await self.post(
            person, f"/requests/{request['id']}/comments", {"note": "Hello", **extra}
        )
        assert response.status_code == 200, response.text
        return dict(response.json())

    async def detail(self, request: dict[str, Any], person: Person) -> dict[str, Any]:
        response = await self.get(person, f"/requests/{request['id']}")
        assert response.status_code == 200, response.text
        return dict(response.json())

    async def done(self, **extra: Any) -> dict[str, Any]:
        assigned = (await self.assign(await self.raise_(**extra))).json()
        response = await self.status(assigned, self.world.worker, "done")
        assert response.status_code == 200, response.text
        return dict(response.json())

    async def set_row(self, request: dict[str, Any], **values: Any) -> None:
        await self.db.execute(
            update(ServiceRequest).where(ServiceRequest.id == UUID(request["id"])).values(**values)
        )
        await self.db.commit()

    async def listed(self, person: Person, query: str) -> list[str]:
        response = await self.get(person, f"/requests?{query}")
        assert response.status_code == 200, response.text
        return [item["id"] for item in response.json()["items"]]

    async def told(self) -> set[UUID]:
        """Who has been notified since the last call."""
        users = set(await self.db.scalars(select(Notification.user_id)))
        await self.db.execute(delete(Notification))
        await self.db.commit()
        return users

    async def add_person(
        self, role: str = "worker", society: World | None = None, **extra: Any
    ) -> Person:
        world = society or self.world
        phone = f"+9198{uuid4().int % 10**8:08d}"
        user = User(
            id=uuid4(),
            firebase_uid=phone.removeprefix("+"),
            phone=phone,
            display_name=f"Extra {role}",
        )
        self.db.add(user)
        await self.db.flush()
        row = SocietyRole(
            id=uuid4(),
            society_id=world.society_id,
            user_id=user.id,
            role=role,
            starts_on=STARTED,
            **extra,
        )
        self.db.add(row)
        await self.db.commit()
        return Person(user.id, phone, row.id)

    async def move_in(self, flat_id: UUID, starts_on: date) -> Person:
        headers_phone = f"+9197{uuid4().int % 10**8:08d}"
        await login(self.client, headers_phone)
        user = (await self.db.scalars(select(User).where(User.phone == headers_phone))).one()
        row = FlatUser(
            id=uuid4(),
            society_id=self.world.society_id,
            flat_id=flat_id,
            user_id=user.id,
            relation="tenant",
            lives_here=True,
            approves_visitors=True,
            sees_bills=False,
            pays_bills=False,
            starts_on=starts_on,
        )
        self.db.add(row)
        await self.db.commit()
        return Person(user.id, headers_phone, row.id)

    async def move_out(self, person: Person) -> None:
        await self.db.execute(
            update(FlatUser)
            .where(FlatUser.id == person.link_id)
            .values(status="ended", ends_on=date.today())
        )
        await self.db.commit()


async def add_category(db: AsyncSession, world: World, name: str = "Plumbing") -> UUID:
    category = ServiceCategory(id=uuid4(), society_id=world.society_id, name=name, target_hours=24)
    db.add(category)
    await db.commit()
    return category.id


@pytest_asyncio.fixture
async def s(client: AsyncClient, db: AsyncSession) -> Setup:
    world = await make_world(db)
    return Setup(client, db, world, await add_category(db, world))


def code(response: Response) -> tuple[int, str]:
    return response.status_code, response.json()["error"]["code"]


def hours_until_due(request: dict[str, Any]) -> float:
    due = datetime.fromisoformat(request["due_at"])
    return (due - datetime.fromisoformat(request["created_at"])).total_seconds() / 3600


# Categories and workers


async def test_only_an_admin_manages_categories(s: Setup) -> None:
    w = s.world
    made = await s.post(w.admin, "/categories", {"name": "Lift", "target_hours": 12})
    assert made.status_code == 201
    assert made.json()["target_hours"] == 12
    assert code(await s.post(w.manager, "/categories", {"name": "Gas"})) == (403, "not_allowed")
    assert code(await s.post(w.admin, "/categories", {"name": "Lift"})) == (409, "category_exists")

    url = f"{w.url}/categories/{made.json()['id']}"
    off = await s.client.patch(url, headers=w.admin.headers, json={"is_active": False})
    assert off.json()["is_active"] is False
    assert off.json()["name"] == "Lift"
    clash = await s.client.patch(url, headers=w.admin.headers, json={"name": "Plumbing"})
    assert code(clash) == (409, "category_exists")
    assert (await s.client.patch(url, headers=w.owner.headers, json={})).status_code == 403

    office = [c["name"] for c in (await s.get(w.manager, "/categories")).json()]
    resident = [c["name"] for c in (await s.get(w.owner, "/categories")).json()]
    assert (office, resident) == (["Lift", "Plumbing"], ["Plumbing"])


async def test_workers_list_shows_skills_and_open_jobs(s: Setup) -> None:
    w = s.world
    url = f"{w.url}/workers/{w.worker.link_id}/categories"
    body = {"category_ids": [str(s.category_id), str(s.category_id)]}
    saved = await s.client.put(url, headers=w.admin.headers, json=body)
    assert saved.json()["category_ids"] == [str(s.category_id)]
    refused = await s.client.put(url, headers=w.secretary.headers, json=body)
    assert refused.status_code == 403

    await s.assign(await s.raise_())
    await s.done()
    (worker,) = (await s.get(w.manager, "/workers")).json()
    assert (worker["name"], worker["open_jobs"]) == ("Prakash Plumber", 1)
    assert worker["category_ids"] == [str(s.category_id)]
    assert (await s.get(w.secretary, "/workers")).status_code == 403

    not_worker = f"{w.url}/workers/{w.admin.link_id}/categories"
    missing = await s.client.put(not_worker, headers=w.admin.headers, json=body)
    assert code(missing) == (404, "worker_not_found")


# Raising


async def test_numbers_start_at_one_and_urgent_halves_the_time(s: Setup) -> None:
    first = await s.raise_()
    second = await s.raise_(priority="urgent", description="Water everywhere")
    assert (first["number"], second["number"]) == (1, 2)
    assert (first["status"], first["version"], first["place"]) == ("queued", 1, "A-101")
    assert hours_until_due(first) == pytest.approx(24, abs=0.01)
    assert hours_until_due(second) == pytest.approx(12, abs=0.01)
    assert first["raised_by"] == "Omkar Owner"
    assert [(e["kind"], e["to_status"], e["by"]) for e in first["timeline"]] == [
        ("created", "queued", "Omkar Owner")
    ]
    assert await s.db.scalar(select(SocietyCounter.last_value)) == 2


async def test_requests_raised_together_get_different_numbers(s: Setup) -> None:
    w = s.world
    people = [w.owner, w.neighbour, w.tenant, w.admin] * 2
    flats = [w.a101, w.b201, w.a102, w.a101] * 2
    made = await asyncio.gather(
        *(s.raise_(person, flat_id=str(flat)) for person, flat in zip(people, flats, strict=True))
    )
    assert sorted(r["number"] for r in made) == list(range(1, 9))


async def test_sending_the_same_request_again_returns_the_saved_one(s: Setup) -> None:
    w = s.world
    body = s.body()
    first = await s.post(w.owner, "/requests", body)
    again = await s.post(w.owner, "/requests", body)
    assert (first.status_code, again.status_code) == (201, 201)
    assert again.json()["number"] == first.json()["number"] == 1
    assert code(await s.post(w.admin, "/requests", body)) == (409, "id_taken")
    assert await s.db.scalar(select(func.count()).select_from(ServiceRequestEvent)) == 1


async def test_the_same_id_sent_twice_at_once_saves_one(s: Setup) -> None:
    body = s.body()
    both = await asyncio.gather(*(s.post(s.world.owner, "/requests", body) for _ in range(2)))
    assert [r.status_code for r in both] == [201, 201]
    assert {r.json()["number"] for r in both} == {1}
    assert (await s.raise_())["number"] == 2


async def test_an_id_used_in_another_society_is_taken(s: Setup, db: AsyncSession) -> None:
    other = await make_world(db, "91000000")
    body = s.body()
    assert (await s.post(s.world.owner, "/requests", body)).status_code == 201
    body |= {"flat_id": str(other.a101), "category_id": str(await add_category(db, other))}
    response = await s.client.post(f"{other.url}/requests", headers=other.owner.headers, json=body)
    assert code(response) == (409, "id_taken")


async def test_residents_use_only_their_flat_or_a_common_area(s: Setup) -> None:
    w = s.world
    other = await s.post(w.owner, "/requests", s.body(flat_id=str(w.b201)))
    assert code(other) == (404, "flat_not_found")
    nowhere = await s.post(w.owner, "/requests", s.body(flat_id=None))
    assert code(nowhere) == (422, "place_required")
    common = await s.raise_(flat_id=None, location_note="Main lobby")
    assert (common["place"], common["flat_id"]) == ("Main lobby", None)
    for person in (w.worker, w.secretary):
        await s.raise_(person, flat_id=None, location_note="Stairs")
        refused = await s.post(person, "/requests", s.body())
        assert code(refused) == (404, "flat_not_found")
    await s.raise_(w.manager, flat_id=str(w.b201))


async def test_the_category_must_be_active_and_of_this_society(s: Setup, db: AsyncSession) -> None:
    other = await make_world(db, "91000000")
    theirs = await add_category(db, other)
    w = s.world
    assert code(await s.post(w.admin, "/requests", s.body(category_id=str(theirs)))) == (
        404,
        "category_not_found",
    )
    assert code(await s.post(w.admin, "/requests", s.body(flat_id=str(other.a101)))) == (
        404,
        "flat_not_found",
    )
    (await db.get_one(ServiceCategory, s.category_id)).is_active = False
    await db.commit()
    assert code(await s.post(w.owner, "/requests", s.body())) == (422, "category_inactive")


# Photos


@pytest_asyncio.fixture
async def photos(s: Setup, monkeypatch: pytest.MonkeyPatch) -> list[UUID]:
    rows = [
        StoredFile(
            id=uuid4(),
            society_id=s.world.society_id,
            purpose="request",
            storage_key=str(uuid4()),
            content_type="image/jpeg",
            size_bytes=1,
        )
        for _ in range(2)
    ]
    s.db.add_all(rows)
    await s.db.commit()
    known = {row.id for row in rows}

    async def require_files(
        db: AsyncSession,
        *,
        society_id: UUID,
        file_ids: Collection[UUID],
        purpose: str,
        user_id: UUID,
    ) -> None:
        assert (society_id, purpose) == (s.world.society_id, "request")
        if not set(file_ids) <= known:
            raise Unprocessable("invalid_file", "That photo cannot be used")

    async def file_links(
        db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]
    ) -> dict[UUID, str]:
        return {file_id: f"https://files/{file_id}" for file_id in file_ids}

    monkeypatch.setattr(files, "require_files", require_files)
    monkeypatch.setattr(files, "file_links", file_links)
    return [row.id for row in rows]


async def test_photos_show_on_their_step(s: Setup, photos: list[UUID]) -> None:
    first, second = (str(p) for p in photos)
    request = await s.raise_(photo_ids=[first, first])
    assert [p["id"] for p in request["timeline"][0]["photos"]] == [first]
    bad = await s.post(s.world.owner, "/requests", s.body(photo_ids=[str(uuid4())]))
    assert code(bad) == (422, "invalid_file")
    assigned = (await s.assign(request)).json()
    done = await s.status(assigned, s.world.worker, "done", photo_ids=[second])
    assert done.json()["timeline"][-1]["photos"] == [
        {"id": second, "url": f"https://files/{second}"}
    ]


async def test_internal_notes_and_photos_are_for_the_office_and_worker(
    s: Setup, photos: list[UUID]
) -> None:
    w = s.world
    request = (await s.assign(await s.raise_())).json()
    seen = await s.comment(
        request, w.admin, note="Bill the builder", is_internal=True, photo_ids=[str(photos[0])]
    )
    assert seen["timeline"][-1]["note"] == "Bill the builder"
    assert seen["allowed"]["comment_internally"] is True
    assert len((await s.detail(request, w.worker))["timeline"][-1]["photos"]) == 1
    for person in (w.owner, w.secretary):
        shown = await s.detail(request, person)
        assert [e["kind"] for e in shown["timeline"]] == ["created", "assigned"]
        assert all(not e["photos"] for e in shown["timeline"])
    for person in (w.owner, w.worker, w.secretary):
        refused = await s.post(
            person, f"/requests/{request['id']}/comments", {"note": "x", "is_internal": True}
        )
        assert code(refused) == (403, "office_only")


# Assigning and status


async def test_the_work_moves_through_its_steps(s: Setup) -> None:
    w = s.world
    request = await s.raise_()
    assert request["allowed"] == {
        "assign": False,
        "statuses": ["cancelled"],
        "reopen": False,
        "rate": False,
        "comment_internally": False,
    }
    assigned = (await s.assign(request)).json()
    assert (assigned["status"], assigned["worker_name"], assigned["version"]) == (
        "assigned",
        "Prakash Plumber",
        2,
    )
    assert (await s.detail(request, w.worker))["allowed"]["statuses"] == [
        "visited",
        "waiting",
        "done",
    ]
    visited = (await s.status(assigned, w.worker, "visited")).json()
    no_reason = await s.status(visited, w.worker, "waiting")
    assert code(no_reason) == (422, "waiting_reason")
    stray = await s.status(visited, w.worker, "done", waiting_for="part")
    assert code(stray) == (422, "waiting_reason")
    waiting = (
        await s.status(visited, w.worker, "waiting", waiting_for="part", expected_on="2027-01-02")
    ).json()
    assert (waiting["waiting_for"], waiting["expected_on"]) == ("part", "2027-01-02")
    again = (
        await s.status(waiting, w.worker, "waiting", waiting_for="vendor", note="Called them")
    ).json()
    assert (again["waiting_for"], again["expected_on"]) == ("vendor", None)
    done = (await s.status(again, w.worker, "done")).json()
    assert (done["status"], done["waiting_for"]) == ("done", None)
    assert [e["to_status"] for e in done["timeline"]] == [
        "queued",
        "assigned",
        "visited",
        "waiting",
        "waiting",
        "done",
    ]
    closed = (await s.status(done, w.owner, "closed")).json()
    assert (closed["status"], closed["version"]) == ("closed", 7)


async def test_status_steps_are_refused_for_the_wrong_person_or_step(s: Setup) -> None:
    w = s.world
    request = await s.raise_()
    assert code(await s.status(request, w.owner, "done")) == (409, "status_not_allowed")
    assigned = (await s.assign(request)).json()
    assert code(await s.status(assigned, w.owner, "done")) == (403, "not_allowed")
    assert code(await s.status(assigned, w.owner, "cancelled")) == (403, "not_allowed")
    assert code(await s.status(assigned, w.secretary, "visited")) == (403, "not_allowed")
    assert (await s.status(assigned, w.neighbour, "visited")).status_code == 404
    cancelled = (await s.status(assigned, w.manager, "cancelled")).json()
    assert cancelled["status"] == "cancelled"
    assert code(await s.status(cancelled, w.admin, "done")) == (409, "status_not_allowed")


async def test_only_the_raiser_cancels_a_queued_request(s: Setup) -> None:
    w = s.world
    request = await s.raise_(w.landlord, flat_id=str(w.a102))
    assert code(await s.status(request, w.tenant, "cancelled")) == (403, "not_allowed")
    assert (await s.status(request, w.landlord, "cancelled")).json()["status"] == "cancelled"


async def test_assigning_is_for_the_office_and_active_workers(s: Setup, db: AsyncSession) -> None:
    w = s.world
    request = await s.raise_()
    assert (await s.assign(request, person=w.worker)).status_code == 403
    assert code(await s.assign(request, w.admin.link_id)) == (404, "worker_not_found")
    other = await make_world(db, "91000000")
    assert code(await s.assign(request, other.worker.link_id)) == (404, "worker_not_found")
    removed = await s.add_person()
    role = await db.get_one(SocietyRole, removed.link_id)
    role.status, role.ends_on = "ended", role.starts_on
    await db.commit()
    assert code(await s.assign(request, removed.link_id)) == (404, "worker_not_found")
    cancelled = (await s.status(request, w.admin, "cancelled")).json()
    assert code(await s.assign(cancelled)) == (409, "status_not_allowed")


async def test_a_new_worker_starts_again_from_assigned(s: Setup) -> None:
    w = s.world
    second = await s.add_person()
    assigned = (await s.assign(await s.raise_())).json()
    waiting = (await s.status(assigned, w.worker, "waiting", waiting_for="part")).json()
    same = (await s.assign(waiting)).json()
    assert (same["status"], same["waiting_for"]) == ("waiting", "part")
    moved = (await s.assign(same, second.link_id)).json()
    assert (moved["status"], moved["waiting_for"]) == ("assigned", None)
    assert moved["assigned_to_role_id"] == str(second.link_id)
    assert (await s.get(w.worker, f"/requests/{moved['id']}")).status_code == 404


async def test_an_old_version_is_refused(s: Setup) -> None:
    request = await s.raise_()
    assert (await s.assign(request)).status_code == 200
    assert code(await s.assign(request)) == (409, "request_changed")
    assert code(await s.status(request, s.world.owner, "cancelled")) == (409, "request_changed")


async def test_two_office_users_changing_one_request_keep_one_change(s: Setup) -> None:
    w = s.world
    request = await s.raise_()
    second = await s.add_person()
    both = await asyncio.gather(
        s.assign(request), s.assign(request, second.link_id, person=w.manager)
    )
    assert sorted(r.status_code for r in both) == [200, 409]
    assert next(code(r) for r in both if r.status_code == 409) == (409, "request_changed")
    final = await s.detail(request, w.admin)
    assert final["version"] == 2
    assert [e["kind"] for e in final["timeline"]] == ["created", "assigned"]


# Reopen, rate, close


async def test_reopening_queues_it_again(s: Setup) -> None:
    w = s.world
    done = await s.done()
    old_due = done["due_at"]
    url = f"/requests/{done['id']}/reopen"
    body = {"version": done["version"], "note": "Still leaking"}
    assert code(await s.post(w.secretary, url, body)) == (403, "not_allowed")
    assert code(await s.post(w.worker, url, body)) == (403, "not_allowed")
    reopened = (await s.post(w.owner, url, body)).json()
    assert (reopened["status"], reopened["worker_name"]) == ("queued", None)
    assert reopened["assigned_to_role_id"] is None
    assert reopened["due_at"] > old_due
    last = reopened["timeline"][-1]
    assert (last["kind"], last["from_status"], last["note"]) == (
        "reopened",
        "done",
        "Still leaking",
    )
    assert await s.db.scalar(select(ServiceRequest.reopened_count)) == 1
    again = await s.post(w.owner, url, {"version": reopened["version"], "note": "x"})
    assert code(again) == (409, "status_not_allowed")


async def test_reopening_is_too_late_after_fourteen_days(s: Setup) -> None:
    done = await s.done()
    await s.set_row(done, done_at=datetime.now(UTC) - timedelta(days=15))
    assert (await s.detail(done, s.world.admin))["allowed"]["reopen"] is False
    response = await s.post(
        s.world.admin,
        f"/requests/{done['id']}/reopen",
        {"version": done["version"], "note": "x"},
    )
    assert code(response) == (409, "reopen_too_late")


async def test_only_the_raiser_rates_a_closed_request(s: Setup) -> None:
    w = s.world
    done = await s.done()

    async def rate(person: Person, rating: int) -> Response:
        return await s.client.put(
            f"{w.url}/requests/{done['id']}/rating",
            headers=person.headers,
            json={"rating": rating},
        )

    assert code(await rate(w.owner, 4)) == (409, "status_not_allowed")
    await s.status(done, w.admin, "closed")
    assert code(await rate(w.admin, 1)) == (403, "not_allowed")
    assert (await rate(w.owner, 2)).json()["rating"] == 2
    changed = (await rate(w.owner, 5)).json()
    assert changed["rating"] == 5
    assert [e["kind"] for e in changed["timeline"]][-2:] == ["rated", "rated"]
    assert changed["version"] == done["version"] + 1


async def test_the_flat_rates_work_the_office_logged_for_it(s: Setup) -> None:
    w = s.world
    done = await s.done(person=w.admin)
    await s.status(done, w.admin, "closed")
    path = f"/requests/{done['id']}"
    assert (await s.get(w.admin, path)).json()["allowed"]["rate"] is False
    assert (await s.get(w.owner, path)).json()["allowed"]["rate"] is True
    url = f"{w.url}{path}/rating"
    refused = await s.client.put(url, headers=w.admin.headers, json={"rating": 5})
    assert code(refused) == (403, "not_allowed")
    rated = await s.client.put(url, headers=w.owner.headers, json={"rating": 3})
    assert rated.json()["rating"] == 3


async def test_done_requests_close_themselves(s: Setup) -> None:
    old, fresh = await s.done(), await s.done()
    await s.set_row(old, done_at=datetime.now(UTC) - timedelta(days=4))
    await s.set_row(fresh, done_at=datetime.now(UTC) - timedelta(days=2))
    await s.told()
    every, close = PERIODIC_HANDLERS["close_done_requests"]
    assert every == 900
    await close(s.db)
    await s.db.commit()

    closed = await s.detail(old, s.world.owner)
    assert (closed["status"], closed["version"]) == ("closed", old["version"] + 1)
    assert (closed["timeline"][-1]["by"], closed["timeline"][-1]["to_status"]) == (
        "System",
        "closed",
    )
    assert (await s.detail(fresh, s.world.owner))["status"] == "done"
    assert await s.told() == {s.world.owner.user_id}


# Who sees what


async def test_another_society_sees_nothing(s: Setup, db: AsyncSession) -> None:
    other = await make_world(db, "91000000")
    request = await s.raise_()
    path = f"{s.world.url}/requests/{request['id']}"
    for url in (s.world.url + "/requests?view=office", path, s.world.url + "/categories"):
        assert (await s.client.get(url, headers=other.admin.headers)).status_code == 404
    # Their own society's address with our id.
    assert (
        await s.client.get(f"{other.url}/requests/{request['id']}", headers=other.admin.headers)
    ).status_code == 404
    theirs = await s.client.post(
        f"{other.url}/requests/{request['id']}/assign",
        headers=other.admin.headers,
        json={"version": 1, "role_id": str(other.worker.link_id)},
    )
    assert code(theirs) == (404, "request_not_found")


async def test_who_can_open_a_request(s: Setup) -> None:
    w = s.world
    request = await s.raise_(w.tenant, flat_id=str(w.a102))
    for person in (w.tenant, w.landlord, w.admin, w.manager, w.secretary):
        await s.detail(request, person)
    for person in (w.owner, w.neighbour, w.worker):
        assert code(await s.get(person, f"/requests/{request['id']}")) == (
            404,
            "request_not_found",
        )
    seen = await s.detail(request, w.secretary)
    assert seen["allowed"]["statuses"] == []
    assert seen["allowed"]["assign"] is seen["allowed"]["reopen"] is False
    await s.comment(request, w.secretary)
    in_b = await s.raise_(w.neighbour, flat_id=str(w.b201))
    assert (await s.get(w.secretary, f"/requests/{in_b['id']}")).status_code == 404


async def test_each_view_lists_only_its_own(s: Setup) -> None:
    w = s.world
    a101 = await s.raise_()
    a102 = await s.raise_(w.tenant, flat_id=str(w.a102))
    b201 = await s.raise_(w.neighbour, flat_id=str(w.b201))
    common = await s.raise_(flat_id=None, location_note="Lobby")
    await s.assign(b201)

    assert await s.listed(w.admin, "view=office") == [
        common["id"],
        b201["id"],
        a102["id"],
        a101["id"],
    ]
    assert await s.listed(w.secretary, "view=block") == [a102["id"], a101["id"]]
    assert await s.listed(w.worker, "view=jobs") == [b201["id"]]
    assert await s.listed(w.owner, "view=mine") == [common["id"], a101["id"]]
    assert await s.listed(w.landlord, "view=mine") == [a102["id"]]
    for person, view in (
        (w.owner, "office"),
        (w.secretary, "office"),
        (w.admin, "block"),
        (w.admin, "jobs"),
        (w.owner, "jobs"),
    ):
        assert code(await s.get(person, f"/requests?view={view}")) == (403, "not_your_view")


async def test_lists_filter_and_page(s: Setup, db: AsyncSession) -> None:
    w = s.world
    lift = await add_category(db, w, "Lift")
    first = await s.raise_()
    second = await s.raise_(category_id=str(lift))
    third = await s.raise_()
    await s.assign(third)
    past = datetime.now(UTC) - timedelta(hours=1)
    await s.set_row(first, due_at=past)

    office = w.admin
    assert await s.listed(office, "view=office&status=assigned") == [third["id"]]
    assert await s.listed(office, "view=office&status=assigned&status=queued") == [
        third["id"],
        second["id"],
        first["id"],
    ]
    assert await s.listed(office, f"view=office&category_id={lift}") == [second["id"]]
    assert await s.listed(office, "view=office&overdue=true") == [first["id"]]

    page = (await s.get(office, "/requests?view=office&limit=2")).json()
    assert [i["id"] for i in page["items"]] == [third["id"], second["id"]]
    rest = await s.client.get(
        f"{w.url}/requests",
        headers=office.headers,
        params={"view": "office", "limit": 2, "before": page["next_before"]},
    )
    assert [i["id"] for i in rest.json()["items"]] == [first["id"]]
    assert rest.json()["next_before"] is None
    summary = rest.json()["items"][0]
    assert (summary["category"], summary["place"], summary["is_overdue"]) == (
        "Plumbing",
        "A-101",
        True,
    )


async def test_due_first_puts_the_longest_overdue_on_top_across_pages(s: Setup) -> None:
    now = datetime.now(UTC)
    later, soon, overdue, same = [await s.raise_() for _ in range(4)]
    await s.set_row(later, due_at=now + timedelta(days=2))
    await s.set_row(soon, due_at=now + timedelta(hours=1))
    await s.set_row(overdue, due_at=now - timedelta(days=1))
    await s.set_row(same, due_at=now + timedelta(hours=1))

    seen: list[str] = []
    params: dict[str, str | int] = {"view": "office", "sort": "due", "limit": 1}
    for _ in range(4):
        page = (
            await s.client.get(
                f"{s.world.url}/requests", headers=s.world.admin.headers, params=params
            )
        ).json()
        seen += [i["id"] for i in page["items"]]
        params["before"] = page["next_before"]
    assert page["next_before"] is None
    assert (seen[0], set(seen[1:3]), seen[3]) == (
        overdue["id"],
        {soon["id"], same["id"]},
        later["id"],
    )


async def test_a_done_request_says_when_it_closes(s: Setup) -> None:
    opened, done = await s.raise_(), await s.done()
    at = datetime(2026, 12, 20, 9, 0, tzinfo=UTC)
    await s.set_row(done, done_at=at)
    assert (await s.detail(opened, s.world.owner))["closes_at"] is None
    closes = (await s.detail(done, s.world.owner))["closes_at"]
    assert datetime.fromisoformat(closes) == at + timedelta(days=3)


async def test_counts_for_the_office(s: Setup) -> None:
    w = s.world
    late = await s.raise_()
    await s.set_row(late, due_at=datetime.now(UTC) - timedelta(hours=1))
    await s.assign(await s.raise_())
    done = await s.done()
    await s.set_row(done, due_at=datetime.now(UTC) - timedelta(hours=1))
    assert (await s.get(w.manager, "/requests/counts")).json() == {
        "queued": 1,
        "in_progress": 1,
        "overdue": 1,
        "done": 1,
    }
    assert (await s.get(w.owner, "/requests/counts")).status_code == 403


async def test_a_new_tenant_sees_nothing_from_before(s: Setup) -> None:
    w = s.world
    old = await s.raise_(w.tenant, flat_id=str(w.a102))
    await s.set_row(old, created_at=datetime.now(UTC) - timedelta(days=10))
    await s.move_out(w.tenant)
    new = await s.move_in(w.a102, date.today() - timedelta(days=2))

    assert await s.listed(new, "view=mine") == []
    assert (await s.get(new, f"/requests/{old['id']}")).status_code == 404
    comment = await s.post(new, f"/requests/{old['id']}/comments", {"note": "x"})
    assert comment.status_code == 404
    fresh = await s.raise_(new, flat_id=str(w.a102))
    assert await s.listed(new, "view=mine") == [fresh["id"]]


async def test_a_tenant_who_moved_out_is_refused_and_not_told(s: Setup) -> None:
    w = s.world
    request = await s.raise_(w.tenant, flat_id=str(w.a102))
    await s.move_out(w.tenant)
    await s.told()
    assert (await s.get(w.tenant, f"/requests/{request['id']}")).status_code == 404
    await s.assign(request)
    assert await s.told() == {w.worker.user_id}
    await s.comment(request, w.admin)
    assert await s.told() == {w.worker.user_id, w.manager.user_id}


async def test_a_request_from_before_stays_visible_to_who_raised_it(s: Setup) -> None:
    w = s.world
    request = await s.raise_()
    await s.set_row(request, created_at=datetime(2020, 1, 1, tzinfo=UTC))
    assert await s.listed(w.owner, "view=mine") == [request["id"]]
    await s.detail(request, w.owner)


# Notifications


async def test_the_right_people_are_told(s: Setup) -> None:
    w = s.world
    office = {w.admin.user_id, w.manager.user_id}
    request = await s.raise_()
    assert await s.told() == office
    assigned = (await s.assign(request)).json()
    assert await s.told() == {w.worker.user_id, w.owner.user_id}
    visited = (await s.status(assigned, w.worker, "visited")).json()
    assert await s.told() == {w.owner.user_id}
    await s.comment(request, w.owner)
    assert await s.told() == office | {w.worker.user_id}
    await s.comment(request, w.admin)
    assert await s.told() == {w.owner.user_id, w.worker.user_id, w.manager.user_id}
    await s.comment(request, w.admin, is_internal=True)
    assert await s.told() == {w.worker.user_id, w.manager.user_id}
    done = (await s.status(await s.detail(visited, w.worker), w.worker, "done")).json()
    await s.told()
    await s.post(
        w.owner, f"/requests/{done['id']}/reopen", {"version": done["version"], "note": "x"}
    )
    assert await s.told() == office


async def test_residents_hear_about_a_request_the_office_logged_for_them(s: Setup) -> None:
    w = s.world
    request = await s.raise_(w.manager)
    assert await s.told() == {w.admin.user_id, w.owner.user_id}
    assigned = (await s.assign(request)).json()
    assert await s.told() == {w.worker.user_id, w.owner.user_id, w.manager.user_id}
    await s.comment(request, w.admin, is_internal=True)
    assert w.owner.user_id not in await s.told()
    await s.set_row(request, created_at=datetime(2020, 1, 1, tzinfo=UTC))  # before they moved in
    assert (await s.status(assigned, w.worker, "visited")).status_code == 200
    assert await s.told() == {w.manager.user_id}


async def test_a_notification_opens_the_request(s: Setup) -> None:
    request = await s.raise_()
    link = await s.db.scalar(select(Notification.link).limit(1))
    assert link == {
        "screen": "request",
        "society_id": str(s.world.society_id),
        "id": request["id"],
    }


async def test_common_area_updates_reach_only_a_raiser_still_in_the_society(s: Setup) -> None:
    w = s.world
    request = await s.raise_(w.tenant, flat_id=None, location_note="Lift")
    await s.told()
    assigned = (await s.assign(request)).json()
    assert await s.told() == {w.tenant.user_id, w.worker.user_id}
    await s.move_out(w.tenant)
    assert (await s.status(assigned, w.worker, "done")).status_code == 200
    assert await s.told() == set()


async def test_a_comment_does_not_block_the_offices_next_change(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    category = ServiceCategory(id=uuid4(), society_id=world.society_id, name="Garden")
    db.add(category)
    await db.commit()
    body = {
        "id": str(uuid4()),
        "flat_id": str(world.a101),
        "category_id": str(category.id),
        "title": "Tap",
    }
    url = f"{world.url}/requests"
    created = await client.post(url, headers=world.owner.headers, json=body)
    assert created.status_code == 201, created.text
    url += f"/{body['id']}"
    note = {"note": "Please hurry"}
    commented = await client.post(url + "/comments", headers=world.owner.headers, json=note)
    assert commented.status_code == 200, commented.text
    assign = {
        "version": created.json()["version"],
        "role_id": str(world.worker.link_id),
    }
    assigned = await client.post(url + "/assign", headers=world.manager.headers, json=assign)
    assert assigned.status_code == 200, assigned.text
