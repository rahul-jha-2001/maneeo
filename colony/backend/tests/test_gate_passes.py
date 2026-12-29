import asyncio
from collections.abc import Iterator
from datetime import date, timedelta
from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient, Response
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate import daily_help, passes
from src.gate.models import VisitorPass
from src.notifications.models import Notification
from src.properties.models import FlatUser
from src.shared.models import utc_now
from tests.test_gate_files import fake_files
from tests.test_gate_support import Guard, ago, later, login_guard, make_gate
from tests.world import Person, World, make_world


async def make_pass(
    client: AsyncClient, world: World, person: Person, flat: UUID, **extra: Any
) -> Response:
    body = {
        "id": str(uuid4()),
        "flat_id": str(flat),
        "visitor_name": "Ravi",
        "valid_from": ago(hours=1),
        "valid_until": later(days=1),
        **extra,
    }
    return await client.post(f"{world.url}/passes", json=body, headers=person.headers)


async def test_pass_lets_the_guest_in_and_finishes_at_its_maximum(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    created = await make_pass(client, world, world.owner, world.a101, max_entries=2)
    assert created.status_code == 201, created.text
    pass_ = created.json()
    assert len(pass_["code"]) == 6 and pass_["code"].isdigit() and pass_["status"] == "active"
    looked_up = (
        await client.post(f"{guard.url}/codes", json={"code": pass_["code"]}, headers=guard.headers)
    ).json()
    assert looked_up["pass"]["entries_left"] == 2

    # Pass arrival still requires a photo.
    no_photo = await guard.post_visit(world.a101, pass_id=pass_["id"], photo=False)
    assert no_photo.status_code == 422 and no_photo.json()["error"]["code"] == "photo_required"

    visit_id = str(uuid4())
    photo_id = await guard.upload_photo()
    first = await guard.post_visit(
        world.a101, visit_id=visit_id, pass_id=pass_["id"], photo_id=photo_id
    )
    assert first.status_code == 201
    # Sending the same visit id again returns the saved visit and uses no second pass entry.
    retry = await guard.post_visit(
        world.a101, visit_id=visit_id, pass_id=pass_["id"], photo_id=photo_id
    )
    assert retry.status_code == 201 and retry.json()["id"] == visit_id
    (listed,) = (await client.get(f"{world.url}/passes", headers=world.owner.headers)).json()
    assert listed["status"] == "active" and listed["used_entries"] == 1

    # Second arrival uses the second and final entry.
    await guard.arrive(world.a101, pass_id=pass_["id"])
    visit = (await guard.visits())[0]
    assert visit["status"] == "approved" and visit["flats"][0]["decided_via"] == "pass"
    (listed,) = (await client.get(f"{world.url}/passes", headers=world.owner.headers)).json()
    assert listed["status"] == "finished" and listed["used_entries"] == 2

    # Retrying the first visit id STILL succeeds even though the pass is now finished!
    retry_after = await guard.post_visit(
        world.a101, visit_id=visit_id, pass_id=pass_["id"], photo_id=photo_id
    )
    assert retry_after.status_code == 201

    exhausted = await guard.post_visit(world.a101, pass_id=pass_["id"])
    assert exhausted.status_code == 409 and exhausted.json()["error"]["code"] == "invalid_pass"
    notes = list(await db.scalars(select(Notification.kind)))
    assert notes == ["visitor_arrived", "visitor_arrived"]


async def test_two_gates_cannot_both_use_the_last_entry(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    other = await login_guard(client, world, world.manager, gate_name="Side Gate")
    pass_id = (await make_pass(client, world, world.owner, world.a101)).json()["id"]

    async def use(actor: Guard) -> int:
        res = await actor.post_visit(world.a101, pass_id=pass_id)
        return res.status_code

    assert sorted(await asyncio.gather(use(guard), use(other))) == [201, 409]


async def test_one_pass_entry_sent_twice_at_once_is_saved_once(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    for _ in range(8):
        pass_id = (await make_pass(client, world, world.owner, world.a101)).json()["id"]
        entry = {"visit_id": str(uuid4()), "pass_id": pass_id}
        photo_id = await guard.upload_photo()
        answers = await asyncio.gather(
            *(guard.post_visit(world.a101, photo_id=photo_id, **entry) for _ in range(3))
        )
        assert [a.status_code for a in answers] == [201] * 3, [a.text for a in answers]
    assert len(await guard.visits()) == 8


async def test_a_dead_pass_lets_nobody_in(client: AsyncClient, db: AsyncSession) -> None:
    world, guard = await make_gate(client, db)
    used_up = (await make_pass(client, world, world.owner, world.a101)).json()["id"]
    await guard.arrive(world.a101, pass_id=used_up)
    cancelled = (await make_pass(client, world, world.owner, world.a101)).json()["id"]
    await client.post(f"{world.url}/passes/{cancelled}/cancel", headers=world.owner.headers)
    expired = (await make_pass(client, world, world.owner, world.a101)).json()["id"]
    await db.execute(
        update(VisitorPass)
        .where(VisitorPass.id == UUID(expired))
        .values(valid_from=utc_now() - timedelta(days=3), valid_until=utc_now() - timedelta(days=2))
    )
    await db.commit()
    for dead in (used_up, cancelled, expired):
        res = await guard.post_visit(world.a101, pass_id=dead)
        assert res.status_code == 409 and res.json()["error"]["code"] == "invalid_pass"


async def test_a_pass_dies_when_its_maker_moves_out(client: AsyncClient, db: AsyncSession) -> None:
    world, guard = await make_gate(client, db)
    created = (await make_pass(client, world, world.tenant, world.a102)).json()
    await db.execute(
        update(FlatUser)
        .where(FlatUser.id == world.tenant.link_id)
        .values(status="ended", ends_on=date(2026, 12, 26))
    )
    await db.commit()
    lookup = await client.post(
        f"{guard.url}/codes", json={"code": created["code"]}, headers=guard.headers
    )
    assert lookup.status_code == 404 and lookup.json()["error"]["code"] == "code_not_found"
    res = await guard.post_visit(world.a102, pass_id=created["id"])
    assert res.status_code == 409 and res.json()["error"]["code"] == "invalid_pass"


async def test_pass_rules(client: AsyncClient, db: AsyncSession) -> None:
    world, _ = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    for person in (world.landlord, world.neighbour, world.admin):
        flat = world.a102
        assert (await make_pass(client, world, person, flat)).status_code == 403
    assert (await make_pass(client, world, world.owner, other.a101)).status_code == 404
    for dates in (
        {"valid_until": later(days=31)},
        {"valid_until": ago(hours=2)},
        {"valid_from": ago(days=3), "valid_until": ago(days=2)},
    ):
        response = await make_pass(client, world, world.owner, world.a101, **dates)
        assert response.status_code == 422, response.text

    pass_id = str(uuid4())
    one, two = await asyncio.gather(
        make_pass(client, world, world.owner, world.a101, id=pass_id),
        make_pass(client, world, world.owner, world.a101, id=pass_id),
    )
    assert one.status_code == two.status_code == 201, one.text + two.text
    assert one.json()["code"] == two.json()["code"]
    taken = await make_pass(client, world, world.neighbour, world.b201, id=pass_id)
    assert taken.status_code == 409 and taken.json()["error"]["code"] == "id_taken"

    cancel = f"{world.url}/passes/{pass_id}/cancel"
    assert (await client.post(cancel, headers=world.neighbour.headers)).status_code == 404
    assert (await client.post(cancel, headers=other.owner.headers)).status_code == 404
    done = await client.post(cancel, headers=world.owner.headers)
    assert done.json()["status"] == "cancelled"
    assert (await client.get(f"{world.url}/passes", headers=world.tenant.headers)).json() == []


async def test_codes_are_retried_and_reused_after_expiry(
    client: AsyncClient, db: AsyncSession, monkeypatch: Any
) -> None:
    world, _ = await make_gate(client, db)
    codes: Iterator[str] = iter(["111111", "111111", "222222", "111111"])
    monkeypatch.setattr(passes, "new_code", lambda digits: next(codes))
    first = (await make_pass(client, world, world.owner, world.a101)).json()
    second = (await make_pass(client, world, world.owner, world.a101)).json()
    assert (first["code"], second["code"]) == ("111111", "222222")
    await db.execute(
        update(VisitorPass)
        .where(VisitorPass.id == UUID(first["id"]))
        .values(valid_from=utc_now() - timedelta(days=2), valid_until=utc_now() - timedelta(days=1))
    )
    await db.commit()
    listed = (await client.get(f"{world.url}/passes", headers=world.owner.headers)).json()
    assert {p["id"]: p["status"] for p in listed}[first["id"]] == "expired"
    third = await make_pass(client, world, world.owner, world.a101)
    assert third.json()["code"] == "111111"
    old = await db.get(VisitorPass, UUID(first["id"]))
    assert old is not None and old.status == "finished"
    listed = (await client.get(f"{world.url}/passes", headers=world.owner.headers)).json()
    assert {p["id"]: p["status"] for p in listed}[first["id"]] == "expired"


def labels(helper: dict[str, Any]) -> list[str]:
    return [flat["label"] for flat in helper["flats"]]


async def make_help(
    client: AsyncClient, world: World, *flats: UUID, phone: str | None = "98765 43210"
) -> dict[str, Any]:
    response = await client.post(
        f"{world.url}/daily-help",
        json={
            "name": "Meena",
            "phone": phone,
            "relation": "maid",
            "flat_ids": [str(f) for f in flats],
        },
        headers=world.manager.headers,
    )
    assert response.status_code == 201, response.text
    result: dict[str, Any] = response.json()
    return result


async def test_daily_help_is_let_in_for_their_flats_without_new_photo(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    helper = await make_help(client, world, world.a101, world.a102)
    assert len(helper["code"]) == 4 and helper["phone"] == "+919876543210"
    looked_up = (
        await client.post(
            f"{guard.url}/codes", json={"code": helper["code"]}, headers=guard.headers
        )
    ).json()
    assert looked_up["daily_help"]["code"] == helper["code"]

    visit = await guard.arrive(
        world.a101, world.b201, kind="daily_help", gate_code_id=helper["id"], photo=False
    )
    assert (await guard.enter(visit)).status_code == 200
    flats = {f["label"]: f for f in (await guard.visits())[0]["flats"]}
    assert flats["A-101"]["decided_via"] == "daily_help" and flats["B-201"]["decision"] == "pending"
    kinds = {n.user_id: n.kind for n in await db.scalars(select(Notification))}
    assert kinds == {
        world.owner.user_id: "visitor_arrived",
        world.neighbour.user_id: "visitor_waiting",
    }

    (mine,) = (await client.get(f"{world.url}/daily-help", headers=world.owner.headers)).json()
    assert labels(mine) == ["A-101"] and mine["code"] is None and mine["phone"] is None
    assert mine["inside_since"] is not None
    none = await client.get(f"{world.url}/daily-help", headers=world.neighbour.headers)
    assert none.json() == []
    (office,) = (await client.get(f"{world.url}/daily-help", headers=world.admin.headers)).json()
    assert labels(office) == ["A-101", "A-102"] and office["code"] == helper["code"]


async def test_daily_help_is_managed_by_the_office(client: AsyncClient, db: AsyncSession) -> None:
    world, guard = await make_gate(client, db)
    other = await make_world(db, prefix="80000000")
    helper = await make_help(client, world, world.a101)
    url = f"{world.url}/daily-help/{helper['id']}"
    off = {"is_active": False}
    assert (await client.patch(url, json=off, headers=world.owner.headers)).status_code == 403
    foreign = await client.patch(
        f"{other.url}/daily-help/{helper['id']}", json=off, headers=other.admin.headers
    )
    assert foreign.status_code == 404
    bad_flat = await client.patch(
        url, json={"flat_ids": [str(other.a101)]}, headers=world.admin.headers
    )
    assert bad_flat.status_code == 404
    changed = await client.patch(
        url,
        json={"flat_ids": [str(world.b201)], "relation": "cook", "is_active": False},
        headers=world.admin.headers,
    )
    assert labels(changed.json()) == ["B-201"] and changed.json()["is_active"] is False
    res = await guard.post_visit(world.b201, gate_code_id=helper["id"], photo=False)
    assert res.status_code == 409 and res.json()["error"]["code"] == "unknown_daily_help"
    lookup = await client.post(
        f"{guard.url}/codes", json={"code": helper["code"]}, headers=guard.headers
    )
    assert lookup.status_code == 404 and lookup.json()["error"]["code"] == "code_not_found"


async def test_a_taken_daily_help_code_is_replaced(
    client: AsyncClient, db: AsyncSession, monkeypatch: Any
) -> None:
    world, _ = await make_gate(client, db)
    codes: Iterator[str] = iter(["1111", "1111", "2222", "3333"])
    monkeypatch.setattr(daily_help, "new_code", lambda digits: next(codes))
    first = await make_help(client, world, world.a101)
    url = f"{world.url}/daily-help/{first['id']}"
    await client.patch(url, json={"is_active": False}, headers=world.admin.headers)
    second = await make_help(client, world, world.a101, phone=None)
    assert second["code"] == "1111"
    third = await make_help(client, world, world.b201, phone=None)
    assert third["code"] == "2222"
    back = await client.patch(
        url,
        json={"is_active": True, "flat_ids": [str(world.b201)]},
        headers=world.admin.headers,
    )
    assert back.status_code == 200, back.text
    assert back.json()["code"] == "3333" and labels(back.json()) == ["B-201"]


async def test_the_office_puts_a_photo_on_daily_help(
    client: AsyncClient, db: AsyncSession, monkeypatch: Any
) -> None:
    world, guard = await make_gate(client, db)
    stored = fake_files(monkeypatch)

    async def photo(person: Person, purpose: str = "daily_help") -> str:
        row = await files.store_image(
            db, society_id=world.society_id, purpose=purpose, data=b"x", user_id=person.user_id
        )
        await db.commit()
        return str(row.id)

    helper = await make_help(client, world, world.a101)
    assert helper["photo"] is None
    url = f"{world.url}/daily-help/{helper['id']}"

    async def change(photo_id: str | None) -> Response:
        return await client.patch(url, json={"photo_id": photo_id}, headers=world.admin.headers)

    for unusable in (await photo(world.admin, "visitor"), await photo(world.manager)):
        assert (await change(unusable)).json()["error"]["code"] == "invalid_file"
    first = await photo(world.admin)
    assert (await change(first)).json()["photo"]["id"] == first
    looked_up = (
        await client.post(
            f"{guard.url}/codes", json={"code": helper["code"]}, headers=guard.headers
        )
    ).json()
    assert looked_up["daily_help"]["photo"]["id"] == first
    renamed = await client.patch(url, json={"relation": "cook"}, headers=world.admin.headers)
    assert renamed.json()["photo"]["id"] == first
    second = await photo(world.admin)
    assert (await change(second)).json()["photo"]["id"] == second
    assert stored[UUID(first)] and not stored[UUID(second)]
    assert (await change(None)).json()["photo"] is None and stored[UUID(second)]

    denied = await client.post(
        f"{world.url}/files",
        params={"purpose": "daily_help"},
        files={"file": ("a.jpg", b"x", "image/jpeg")},
        headers=world.owner.headers,
    )
    assert denied.json()["error"]["code"] == "not_allowed"
