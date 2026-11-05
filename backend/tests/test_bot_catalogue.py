import uuid

from sqlalchemy import update

from src.catalog.models import SellingOption
from src.shared.database import async_session_factory
from tests.bot_flow import bot_headers, create_bot_key
from tests.orders_flow import accepted, api, deactivate, place, set_stock, store, sugar


async def two_option_product(
    client, headers, *, name: str = "Tea"
) -> tuple[uuid.UUID, uuid.UUID, uuid.UUID]:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": name,
            "base_unit": "gram",
            "cost_price_paise": 5000,
            "default_selling_price_paise": 1000,
            "opening_stock_base_quantity": 50000,
            "selling_options": [
                {
                    "label": "100 g",
                    "base_units_per_input_unit": 100,
                    "price_paise": 1000,
                    "priced_base_quantity": 100,
                    "kind": "measured",
                    "sort_order": 0,
                },
                {
                    "label": "500 g",
                    "base_units_per_input_unit": 500,
                    "price_paise": 5000,
                    "priced_base_quantity": 500,
                    "kind": "measured",
                    "sort_order": 1,
                },
            ],
        },
    )
    assert res.status_code == 201, res.text
    data = res.json()
    return (
        uuid.UUID(data["id"]),
        uuid.UUID(data["selling_options"][0]["id"]),
        uuid.UUID(data["selling_options"][1]["id"]),
    )


async def deactivate_option(option_id: uuid.UUID) -> None:
    async with async_session_factory() as s:
        await s.execute(
            update(SellingOption).where(SellingOption.id == option_id).values(is_active=False)
        )
        await s.commit()


async def catalogue(client, key: str) -> dict:
    r = await client.get("/api/v1/bot/catalogue", headers=bot_headers(key))
    assert r.status_code == 200, r.text
    body: dict = r.json()
    return body


async def test_catalogue_shows_available_after_accept() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)

        body = await catalogue(c, key)
        product = next(p for p in body["products"] if p["id"] == str(pid))
        assert product["available_base_quantity"] == 98500


async def test_available_never_negative() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)
        await set_stock(pid, 1000)

        body = await catalogue(c, key)
        product = next(p for p in body["products"] if p["id"] == str(pid))
        assert product["available_base_quantity"] == 0


async def test_inactive_products_and_options_are_left_out() -> None:
    async with api() as c:
        _, h = await store(c)
        key = await create_bot_key(c, h)

        inactive_product, _, _ = await two_option_product(c, h, name="Dead product")
        _, first_no, second_no = await two_option_product(c, h, name="No live option")
        two_options, first, second = await two_option_product(c, h, name="Two options")

        await deactivate(inactive_product)
        await deactivate_option(first_no)
        await deactivate_option(second_no)
        await deactivate_option(second)

        body = await catalogue(c, key)
        names = [p["name"] for p in body["products"]]
        assert "Dead product" not in names
        assert "No live option" not in names
        assert "Two options" in names

        product = next(p for p in body["products"] if p["id"] == str(two_options))
        assert [o["id"] for o in product["options"]] == [str(first)]


async def test_etag_gives_304_until_a_revision_moves() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        key = await create_bot_key(c, h)

        first = await c.get("/api/v1/bot/catalogue", headers=bot_headers(key))
        assert first.status_code == 200, first.text
        etag = first.headers["ETag"]

        not_modified = await c.get(
            "/api/v1/bot/catalogue",
            headers={**bot_headers(key), "If-None-Match": etag},
        )
        assert not_modified.status_code == 304
        assert not_modified.content == b""

        order_id = await place(sid, [(pid, oid, 1500)])
        await accepted(c, h, order_id)

        stale = await c.get(
            "/api/v1/bot/catalogue",
            headers={**bot_headers(key), "If-None-Match": etag},
        )
        assert stale.status_code == 200
        assert stale.headers["ETag"] != etag


async def test_products_are_ordered_by_name_and_options_by_sort_order() -> None:
    async with api() as c:
        _, h = await store(c)
        key = await create_bot_key(c, h)
        _, _, _ = await two_option_product(c, h, name="Zebra")
        _, _, _ = await two_option_product(c, h, name="Aardvark")

        body = await catalogue(c, key)
        names = [p["name"] for p in body["products"]]
        assert names == sorted(names)

        zebra = next(p for p in body["products"] if p["name"] == "Zebra")
        assert [o["label"] for o in zebra["options"]] == ["100 g", "500 g"]
