import uuid
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


def _key() -> dict[str, str]:
    return {"Idempotency-Key": str(uuid.uuid4())}


async def _store(client: AsyncClient, uid: str, phone: str) -> dict[str, str]:
    _, _, headers = await bootstrap_test_store(
        client=client, uid=uid, phone=phone, store_name=f"Lifecycle {uid}"
    )
    return headers


async def _product(
    client: AsyncClient, headers: dict[str, str], name: str = "Rice"
) -> dict[str, Any]:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, **_key()},
        json={
            "name": name,
            "barcode": f"code-{uuid.uuid4().hex[:12]}",
            "base_unit": "gram",
            "cost_price_paise": 4000,
            "default_selling_price_paise": 6000,
            "opening_stock_base_quantity": 50000,
            "selling_options": [
                {
                    "label": "per kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 6000,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                    "kind": "measured",
                },
                {
                    "label": "25 kg sack",
                    "base_units_per_input_unit": 25000,
                    "price_paise": 135000,
                    "priced_base_quantity": 25000,
                    "sort_order": 1,
                    "kind": "fixed",
                },
            ],
        },
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


async def _deactivate(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    *,
    version: int | None = None,
    key: str | None = None,
) -> Any:
    return await client.post(
        f"/api/v1/products/{product['id']}/deactivate",
        headers={
            **headers,
            "If-Match": f'"{version if version is not None else product["version"]}"',
            "Idempotency-Key": key or str(uuid.uuid4()),
        },
    )


async def _restore(
    client: AsyncClient,
    headers: dict[str, str],
    product_id: str,
    version: int,
) -> Any:
    return await client.post(
        f"/api/v1/products/{product_id}/restore",
        headers={**headers, "If-Match": f'"{version}"', **_key()},
    )


@pytest.mark.asyncio
async def test_new_product_is_active() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-0", "+919811224400")
        product = await _product(client, headers)

        assert product["is_active"] is True
        assert product["deactivated_at"] is None


@pytest.mark.asyncio
async def test_deactivate_keeps_stock_options_and_barcode_and_bumps_version() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-1", "+919811224401")
        product = await _product(client, headers)

        res = await _deactivate(client, headers, product)

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["is_active"] is False
        assert body["deactivated_at"] is not None
        assert body["version"] == product["version"] + 1
        assert body["stock_base_quantity"] == 50000
        assert body["barcode"] == product["barcode"]
        assert [o["id"] for o in body["selling_options"]] == [
            o["id"] for o in product["selling_options"]
        ]
        assert res.headers["ETag"] == f'"{body["version"]}"'


@pytest.mark.asyncio
async def test_inactive_products_are_hidden_from_list_unless_requested() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-2", "+919811224402")
        kept = await _product(client, headers, "Kept")
        dropped = await _product(client, headers, "Dropped")
        assert (await _deactivate(client, headers, dropped)).status_code == 200

        default = await client.get("/api/v1/products", headers=headers)
        with_inactive = await client.get(
            "/api/v1/products", headers=headers, params={"status": "all"}
        )
        inactive_only = await client.get(
            "/api/v1/products", headers=headers, params={"status": "inactive"}
        )
        by_id = await client.get(f"/api/v1/products/{dropped['id']}", headers=headers)

        assert [p["id"] for p in default.json()["items"]] == [kept["id"]]
        assert {p["id"] for p in with_inactive.json()["items"]} == {kept["id"], dropped["id"]}
        assert [p["id"] for p in inactive_only.json()["items"]] == [dropped["id"]]
        assert by_id.status_code == 200
        assert by_id.json()["is_active"] is False


@pytest.mark.asyncio
async def test_restore_returns_same_product_active() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-3", "+919811224403")
        product = await _product(client, headers)
        off = (await _deactivate(client, headers, product)).json()

        res = await _restore(client, headers, product["id"], off["version"])

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["id"] == product["id"]
        assert body["is_active"] is True
        assert body["deactivated_at"] is None
        assert body["version"] == off["version"] + 1
        assert body["stock_base_quantity"] == 50000
        assert len(body["selling_options"]) == 2


@pytest.mark.asyncio
async def test_stale_version_conflicts_without_changing_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-4", "+919811224404")
        product = await _product(client, headers)

        res = await _deactivate(client, headers, product, version=product["version"] + 5)

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "version_conflict"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["is_active"] is True
        assert current["version"] == product["version"]


@pytest.mark.asyncio
async def test_same_key_retry_returns_same_response() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-5", "+919811224405")
        product = await _product(client, headers)
        key = str(uuid.uuid4())

        first = await _deactivate(client, headers, product, key=key)
        retry = await _deactivate(client, headers, product, key=key)

        assert first.status_code == retry.status_code == 200
        assert retry.json() == first.json()
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["version"] == product["version"] + 1


@pytest.mark.asyncio
async def test_other_store_cannot_deactivate() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner = await _store(client, "life-owner-6", "+919811224406")
        stranger = await _store(client, "life-owner-7", "+919811224407")
        product = await _product(client, owner)

        res = await _deactivate(client, stranger, product)

        assert res.status_code == 404
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=owner)).json()
        assert current["is_active"] is True


@pytest.mark.asyncio
async def test_inactive_product_cannot_be_added_to_a_bill() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-8", "+919811224408")
        product = await _product(client, headers)
        option_id = product["selling_options"][0]["id"]
        await _deactivate(client, headers, product)
        bill = (await client.post("/api/v1/bills", headers={**headers, **_key()})).json()

        res = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={**headers, "If-Match": '"1"', **_key()},
            json={"selling_option_id": option_id, "base_quantity": 1000},
        )

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "product_inactive"
        current = (await client.get(f"/api/v1/bills/{bill['id']}", headers=headers)).json()
        assert current["lines"] == []
        assert current["version"] == 1


@pytest.mark.asyncio
async def test_inactive_product_rejects_stock_receipt_but_allows_correction() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-9", "+919811224409")
        product = await _product(client, headers)
        await _deactivate(client, headers, product)
        url = f"/api/v1/products/{product['id']}/stock-adjustments"

        receipt = await client.post(
            url,
            headers={**headers, **_key()},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "5",
                    "input_unit": "kilogram",
                    "total_cost_paise": 20000,
                    "selling_price_paise": 5000,
                },
            },
        )
        correction = await client.post(
            url,
            headers={**headers, **_key()},
            json={"type": "correction", "delta_base_quantity": -1000, "reason": "spillage"},
        )

        assert receipt.status_code == 409
        assert receipt.json()["error"]["code"] == "product_inactive"
        assert correction.status_code == 200, correction.text
        assert correction.json()["new_stock_base_quantity"] == 49000


@pytest.mark.asyncio
async def test_existing_draft_line_still_checks_out_after_deactivation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-10", "+919811224410")
        product = await _product(client, headers)
        option_id = product["selling_options"][0]["id"]
        bill = (await client.post("/api/v1/bills", headers={**headers, **_key()})).json()
        added = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={**headers, "If-Match": '"1"', **_key()},
            json={"selling_option_id": option_id, "base_quantity": 2000},
        )
        assert added.status_code == 200
        await _deactivate(client, headers, product)

        paid = await client.post(
            f"/api/v1/bills/{bill['id']}/checkout",
            headers={**headers, "If-Match": '"2"', **_key()},
            json={"method": "cash", "amount_tendered_paise": 12000},
        )

        assert paid.status_code == 200, paid.text
        assert paid.json()["status"] == "completed"


@pytest.mark.asyncio
async def test_option_replacement_is_refused_for_inactive_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-11", "+919811224411")
        product = await _product(client, headers)
        loose_id, sack_id = (o["id"] for o in product["selling_options"])
        bill = (await client.post("/api/v1/bills", headers={**headers, **_key()})).json()
        added = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={**headers, "If-Match": '"1"', **_key()},
            json={"selling_option_id": loose_id, "base_quantity": 25000},
        )
        line_id = added.json()["lines"][0]["id"]
        await _deactivate(client, headers, product)

        res = await client.patch(
            f"/api/v1/bills/{bill['id']}/lines/{line_id}",
            headers={**headers, "If-Match": '"2"', **_key()},
            json={"base_quantity": 25000, "selling_option_id": sack_id},
        )

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "product_inactive"
        current = (await client.get(f"/api/v1/bills/{bill['id']}", headers=headers)).json()
        assert current["lines"][0]["selling_option_id"] == loose_id
        assert current["version"] == 2


@pytest.mark.asyncio
async def test_negative_status_filter_lists_only_active_negative_stock_ascending() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "life-owner-neg", "+919811224499")

        async def _create_zero_piece(name: str, opening: int = 0) -> dict[str, Any]:
            res = await client.post(
                "/api/v1/products",
                headers={**headers, **_key()},
                json={
                    "name": name,
                    "barcode": f"neg-{uuid.uuid4().hex[:12]}",
                    "base_unit": "piece",
                    "cost_price_paise": 1000,
                    "default_selling_price_paise": 1500,
                    "opening_stock_base_quantity": opening,
                    "selling_options": [
                        {
                            "label": "1 pc",
                            "base_units_per_input_unit": 1,
                            "price_paise": 1500,
                            "priced_base_quantity": 1,
                            "kind": "fixed",
                        }
                    ],
                },
            )
            assert res.status_code == 201, res.text
            return cast(dict[str, Any], res.json())

        async def _sell(product: dict[str, Any], qty: int) -> None:
            bill = (await client.post("/api/v1/bills", headers={**headers, **_key()})).json()
            opt_id = product["selling_options"][0]["id"]
            added = await client.post(
                f"/api/v1/bills/{bill['id']}/lines",
                headers={**headers, "If-Match": '"1"', **_key()},
                json={"selling_option_id": opt_id, "base_quantity": qty},
            )
            assert added.status_code == 200, added.text
            paid = await client.post(
                f"/api/v1/bills/{bill['id']}/checkout",
                headers={**headers, "If-Match": '"2"', **_key()},
                json={"method": "cash", "amount_tendered_paise": qty * 1500},
            )
            assert paid.status_code == 200, paid.text

        p_minus_1 = await _create_zero_piece("Minus One")
        await _sell(p_minus_1, 1)

        p_minus_5 = await _create_zero_piece("Minus Five")
        await _sell(p_minus_5, 5)

        await _create_zero_piece("Zero Stock", opening=0)
        await _create_zero_piece("Positive Stock", opening=10)

        p_inactive_minus_3 = await _create_zero_piece("Inactive Minus Three")
        await _sell(p_inactive_minus_3, 3)
        refreshed = (
            await client.get(f"/api/v1/products/{p_inactive_minus_3['id']}", headers=headers)
        ).json()
        assert (await _deactivate(client, headers, refreshed)).status_code == 200

        res = await client.get(
            "/api/v1/products",
            headers=headers,
            params={"status": "negative"},
        )
        assert res.status_code == 200, res.text
        items = res.json()["items"]
        assert [p["id"] for p in items] == [p_minus_5["id"], p_minus_1["id"]]
        assert [p["stock_base_quantity"] for p in items] == [-5, -1]
