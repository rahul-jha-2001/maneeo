import asyncio
import uuid
from datetime import timedelta

from httpx import AsyncClient
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.premises.models import Premises
from src.shared.models import utc_now
from tests.conftest import auth_headers, create_premises


async def _create_med(
    client: AsyncClient, headers: dict[str, str], pid: str, name: str = "Dolo 650"
) -> str:
    r = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": name},
    )
    assert r.status_code == 201, r.text
    med_id: str = r.json()["id"]
    return med_id


async def test_receipt_on_unknown_is_409(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550001")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    r = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "receipt", "quantity": 10},
    )
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "stock_unknown"


async def test_opening_then_issue(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550002")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    r1 = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 20},
    )
    assert r1.status_code == 201
    assert r1.json()["delta"] == 20
    assert r1.json()["resulting_on_hand"] == 20

    # Second opening fails
    r_dup = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 5},
    )
    assert r_dup.status_code == 409
    assert r_dup.json()["error"]["code"] == "opening_exists"

    r2 = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "issue", "quantity": 7},
    )
    assert r2.status_code == 201
    assert r2.json()["delta"] == -7
    assert r2.json()["resulting_on_hand"] == 13

    med = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert med["on_hand"] == 13


async def test_issue_below_zero_409_and_on_hand_unchanged(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550003")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 5},
    )
    r = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "issue", "quantity": 6},
    )
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "insufficient_stock"

    med = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert med["on_hand"] == 5


async def test_count_sets_absolute_and_records_delta(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550004")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    r1 = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "count", "quantity": 12},
    )
    assert r1.status_code == 201
    assert r1.json()["delta"] == 12
    assert r1.json()["resulting_on_hand"] == 12

    r2 = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "count", "quantity": 9},
    )
    assert r2.status_code == 201
    assert r2.json()["delta"] == -3
    assert r2.json()["resulting_on_hand"] == 9


async def test_on_hand_equals_ledger_sum_after_mixed_movements(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550005")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    moves = [
        ("opening", 50),
        ("receipt", 25),
        ("issue", 10),
        ("adjustment", -5),
        ("count", 42),
        ("receipt", 8),
    ]
    for kind, qty in moves:
        r = await client.post(
            f"/api/premises/{pid}/stock-movements",
            headers=headers,
            json={"medicine_id": mid, "kind": kind, "quantity": qty},
        )
        assert r.status_code == 201, r.text

    ledger = (
        await client.get(
            f"/api/premises/{pid}/stock-movements?medicine_id={mid}",
            headers=headers,
        )
    ).json()
    assert ledger["total"] == 6
    delta_sum = sum(item["delta"] for item in ledger["items"])

    med = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert med["on_hand"] == 50
    assert med["on_hand"] == delta_sum


async def test_count_does_not_touch_stock_verified_at(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550006")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    r = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "count", "quantity": 10},
    )
    assert r.status_code == 201
    p = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert p["stock_verified_at"] is None


async def test_confirm_sets_stock_verified_at(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550007")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    r = await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    assert r.status_code == 200
    assert r.json()["stock_verified_at"] is not None

    p = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert p["stock_verified_at"] == r.json()["stock_verified_at"]


async def _set_verified(db: AsyncSession, pid: str, days_ago: int) -> None:
    await db.execute(
        update(Premises)
        .where(Premises.id == uuid.UUID(pid))
        .values(stock_verified_at=utc_now() - timedelta(days=days_ago))
    )
    await db.commit()


async def test_confirm_refused_once_stock_is_out_of_date(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers = await auth_headers(client, "+919876550020")
    pid = (await create_premises(client, headers))["id"]
    await _set_verified(db, pid, days_ago=9)

    before = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    r = await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    assert r.status_code == 409, r.text
    assert r.json()["error"]["code"] == "stock_out_of_date"
    after = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    # Unchanged: only a fresh upload brings out of date stock back.
    assert after["stock_verified_at"] == before["stock_verified_at"]


async def test_confirm_allowed_within_the_week(client: AsyncClient, db: AsyncSession) -> None:
    headers = await auth_headers(client, "+919876550021")
    pid = (await create_premises(client, headers))["id"]
    await _set_verified(db, pid, days_ago=5)

    r = await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    assert r.status_code == 200, r.text


async def test_concurrent_issues_never_go_negative(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876550008")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    mid = await _create_med(client, headers, pid)

    r_open = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 10},
    )
    assert r_open.status_code == 201

    async def do_issue() -> int:
        r = await client.post(
            f"/api/premises/{pid}/stock-movements",
            headers=headers,
            json={"medicine_id": mid, "kind": "issue", "quantity": 6},
        )
        return r.status_code

    statuses = await asyncio.gather(do_issue(), do_issue())
    assert sorted(statuses) == [201, 409]

    med = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert med["on_hand"] == 4
