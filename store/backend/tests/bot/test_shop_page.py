import re
import uuid

import pytest
from httpx import AsyncClient
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.config import get_settings
from src.stores.models import Store
from src.stores.public_page import new_public_slug
from tests.bot.conftest import connect
from tests.bot.test_signup_sessions import PAGE, start
from tests.bot.test_signup_sessions import browser as browser
from tests.orders_flow import store

SUFFIX = "-[a-hj-km-np-z2-9]{4}"


@pytest.mark.parametrize(
    "name,base",
    [
        ("Rahul Store", "rahul-store"),
        ("  --A&B:  Kirana (No. 1)!  ", "a-b-kirana-no-1"),
        ("किराना दुकान", "shop"),
        ("x" * 80, "x" * 40),
        ("y" * 39 + " tail", "y" * 39),
    ],
)
def test_slug(name: str, base: str) -> None:
    slug = new_public_slug(name)
    assert re.fullmatch(base + SUFFIX, slug)
    assert len(slug) <= 45


async def test_insert_without_slug_gets_database_default(db: AsyncSession) -> None:
    # What an API image older than the column does during a deploy or rollback.
    slug = await db.scalar(
        text(
            "INSERT INTO stores (id, name, currency_code, store_type, join_code, created_at,"
            " updated_at) VALUES (gen_random_uuid(), 'Old', 'INR', 'kirana_grocery', 'OLDIM1',"
            " now(), now()) RETURNING public_slug"
        )
    )
    assert slug and re.fullmatch("shop-[0-9a-f]{8}", slug)


async def test_new_store_gets_a_slug(browser: AsyncClient, db: AsyncSession) -> None:
    sid, _ = await store(browser)
    row = await db.get(Store, uuid.UUID(sid))
    assert row and re.fullmatch("test-supermarket" + SUFFIX, row.public_slug)


async def test_shop_page(
    browser: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    sid, _ = await store(browser)
    row = await db.get(Store, uuid.UUID(sid))
    assert row
    row.name = "Tom <b>&</b> Sons"
    await db.commit()

    response = await browser.get(f"/s/{row.public_slug}")
    assert response.status_code == 200
    assert "<h1>Tom &lt;b&gt;&amp;&lt;/b&gt; Sons</h1>" in response.text
    assert "<title>Tom &lt;b&gt;&amp;&lt;/b&gt; Sons · Maneeo</title>" in response.text
    assert "wa.me" not in response.text
    assert "default-src 'none'" in response.headers["content-security-policy"]
    assert response.headers["cache-control"] == "public, max-age=300"
    assert response.headers["referrer-policy"] == "strict-origin-when-cross-origin"

    await connect(db, row.id, "111")
    response = await browser.get(f"/s/{row.public_slug}")
    assert 'href="https://wa.me/911234567890">Chat on WhatsApp</a>' in response.text


async def test_unknown_shop_page(browser: AsyncClient) -> None:
    response = await browser.get("/s/nobody-k7m2")
    assert response.status_code == 404
    assert "text/html" in response.headers["content-type"]
    assert "content-security-policy" in response.headers


async def test_handoff_prefills_business(browser: AsyncClient, db: AsyncSession) -> None:
    sid, h = await store(browser)
    row = await db.get(Store, uuid.UUID(sid))
    assert row and get_settings().SHOP_PAGE_BASE_URL == "https://maneeo.shop"
    response = await browser.post(PAGE + "/handoff", json=await start(browser, h))
    assert response.status_code == 200
    assert response.json()["setup"] == {
        "business": {
            "name": "Test Supermarket",
            "website": f"https://maneeo.shop/s/{row.public_slug}",
            "address": {"country": "IN"},
            "timezone": "UTC+05:30",
            "phone": {"code": 91, "number": "9800000099"},
        }
    }
