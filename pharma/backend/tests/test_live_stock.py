"""Confirming stock puts it on the live customer page without a new publish."""

import uuid
from datetime import timedelta
from pathlib import Path
from typing import Any

from httpx import AsyncClient
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.models import AuditEvent
from src.premises.models import Premises
from src.publishing.models import Publication
from src.shared.models import utc_now
from tests.conftest import auth_headers, create_premises
from tests.test_publish import _setup_publishable_premises

FIXTURES = Path(__file__).parent / "fixtures"


async def _publish(client: AsyncClient, headers: dict[str, str], pid: str) -> uuid.UUID:
    r = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert r.status_code == 201
    return uuid.UUID(r.json()["id"])


async def _page(client: AsyncClient, slug: str) -> dict[str, Any]:
    r = await client.get(f"/api/public/p/{slug}")
    assert r.status_code == 200
    body: dict[str, Any] = r.json()
    return body


def _brands(page: dict[str, Any]) -> list[str]:
    return [m["brand_name"] for m in page["snapshot"]["stock"]]


async def _add_medicine(client: AsyncClient, headers: dict[str, str], pid: str, name: str) -> None:
    med = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": name, "mrp_paise": 1000, "sale_price_paise": 900},
    )
    assert med.status_code == 201
    mv = await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": med.json()["id"], "kind": "opening", "quantity": 5},
    )
    assert mv.status_code == 201


async def test_confirm_puts_new_stock_and_date_on_live_page(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876600001", slug="live-stock-shop"
    )
    pid = premises["id"]
    pub_id = await _publish(client, headers, pid)

    # Stock last checked 6 days ago, still within the week.
    six_days_ago = utc_now() - timedelta(days=6)
    await db.execute(
        update(Premises).where(Premises.id == uuid.UUID(pid)).values(stock_verified_at=six_days_ago)
    )
    await db.execute(
        update(Publication).where(Publication.id == pub_id).values(stock_verified_at=six_days_ago)
    )
    await db.commit()

    await _add_medicine(client, headers, pid, "Azithral 500")
    # A stock entry alone does not reach customers.
    assert _brands(await _page(client, "live-stock-shop")) == ["Dolo 650"]

    conf = await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    assert conf.status_code == 200

    page = await _page(client, "live-stock-shop")
    assert _brands(page) == ["Azithral 500", "Dolo 650"]
    assert page["stock_verified_at"] == conf.json()["stock_verified_at"]
    assert page["is_stale"] is False

    # Same live page, no new publish.
    count = (
        await db.execute(select(Publication).where(Publication.premises_id == uuid.UUID(pid)))
    ).all()
    assert len(count) == 1
    events = (
        (
            await db.execute(
                select(AuditEvent).where(
                    AuditEvent.premises_id == uuid.UUID(pid),
                    AuditEvent.action == "publication.stock_refreshed",
                )
            )
        )
        .scalars()
        .all()
    )
    assert len(events) == 1


async def test_confirm_keeps_published_name_and_link(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876600002", slug="named-shop"
    )
    pid = premises["id"]
    await _publish(client, headers, pid)
    published_name = (await _page(client, "named-shop"))["snapshot"]["premises"]["name"]

    r = await client.patch(f"/api/premises/{pid}", headers=headers, json={"name": "Brand New Name"})
    assert r.status_code == 200
    conf = await client.post(f"/api/premises/{pid}/stock/confirm", headers=headers)
    assert conf.status_code == 200

    page = await _page(client, "named-shop")
    assert page["slug"] == "named-shop"
    assert page["snapshot"]["premises"]["name"] == published_name
    after = await client.get(f"/api/premises/{pid}", headers=headers)
    assert after.json()["name_publish_pending"] is True


async def test_stock_file_puts_new_stock_on_live_page(client: AsyncClient) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876600003", slug="file-stock-shop"
    )
    pid = premises["id"]
    await _publish(client, headers, pid)

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "full_replace"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    done = await client.post(
        f"/api/premises/{pid}/imports/{up.json()['job_id']}/confirm",
        headers=headers,
        json={},
    )
    assert done.status_code == 200

    page = await _page(client, "file-stock-shop")
    # Crocin comes only from the file; it reaches customers without a publish.
    assert "Crocin 500" in _brands(page)
    assert page["is_stale"] is False


async def test_confirm_before_first_publish_has_no_live_page(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876600004")
    premises = await create_premises(client, headers, slug="not-yet-live")
    conf = await client.post(f"/api/premises/{premises['id']}/stock/confirm", headers=headers)
    assert conf.status_code == 200
    page = await client.get("/api/public/p/not-yet-live")
    assert page.status_code == 404
