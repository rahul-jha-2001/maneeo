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
        client=client, uid=uid, phone=phone, store_name=f"Options {uid}"
    )
    return headers


async def _pie(client: AsyncClient, headers: dict[str, str]) -> dict[str, Any]:
    """One piece product with a single, a box of 12 and a box of 24."""
    res = await client.post(
        "/api/v1/products",
        headers={**headers, **_key()},
        json={
            "name": "Choco Pie",
            "base_unit": "piece",
            "cost_price_paise": 1000,
            "default_selling_price_paise": 1500,
            "opening_stock_base_quantity": 240,
            "selling_options": [
                {
                    "label": "Single pie",
                    "base_units_per_input_unit": 1,
                    "price_paise": 1500,
                    "priced_base_quantity": 1,
                    "sort_order": 0,
                    "kind": "fixed",
                },
                {
                    "label": "Box of 12",
                    "base_units_per_input_unit": 12,
                    "price_paise": 16000,
                    "priced_base_quantity": 12,
                    "sort_order": 1,
                    "kind": "fixed",
                    "barcode": f"box12-{uuid.uuid4().hex[:8]}",
                },
                {
                    "label": "Box of 24",
                    "base_units_per_input_unit": 24,
                    "price_paise": 30000,
                    "priced_base_quantity": 24,
                    "sort_order": 2,
                    "kind": "fixed",
                },
            ],
        },
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


def _as_input(option: dict[str, Any], **overrides: Any) -> dict[str, Any]:
    body: dict[str, Any] = {
        "id": option["id"],
        "label": option["label"],
        "base_units_per_input_unit": option["base_units_per_input_unit"],
        "price_paise": option["price_paise"],
        "priced_base_quantity": option["priced_base_quantity"],
        "sort_order": option["sort_order"],
        "kind": option["kind"],
        "is_active": option["is_active"],
    }
    body.update(overrides)
    return body


async def _patch(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    options: list[dict[str, Any]],
    *,
    version: int | None = None,
) -> Any:
    v = version if version is not None else product["version"]
    return await client.patch(
        f"/api/v1/products/{product['id']}",
        headers={**headers, "If-Match": f'"{v}"', **_key()},
        json={"selling_options": options},
    )


def _full(product: dict[str, Any], **changes: Any) -> list[dict[str, Any]]:
    """Full option list; `changes` maps label -> overrides."""
    return [_as_input(o, **changes.get(o["label"], {})) for o in product["selling_options"]]


@pytest.mark.asyncio
async def test_response_is_one_list_of_all_options() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-0", "+919811225500")
        product = await _pie(client, headers)

        assert "retired_selling_options" not in product
        assert [o["label"] for o in product["selling_options"]] == [
            "Single pie",
            "Box of 12",
            "Box of 24",
        ]
        assert all(o["is_active"] for o in product["selling_options"])


@pytest.mark.asyncio
async def test_turning_an_option_off_and_on_keeps_id_and_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-1", "+919811225501")
        product = await _pie(client, headers)
        box = next(o for o in product["selling_options"] if o["label"] == "Box of 12")

        off = await _patch(
            client, headers, product, _full(product, **{"Box of 12": {"is_active": False}})
        )

        assert off.status_code == 200, off.text
        off_body = off.json()
        off_box = next(o for o in off_body["selling_options"] if o["id"] == box["id"])
        assert off_box["is_active"] is False
        assert off_box["barcode"] == box["barcode"]
        assert off_box["version"] == box["version"] + 1
        assert off_body["version"] == product["version"] + 1

        on = await _patch(
            client, headers, off_body, _full(off_body, **{"Box of 12": {"is_active": True}})
        )

        assert on.status_code == 200, on.text
        on_box = next(o for o in on.json()["selling_options"] if o["id"] == box["id"])
        assert on_box["is_active"] is True
        assert on_box["barcode"] == box["barcode"]
        assert len(on.json()["selling_options"]) == 3


@pytest.mark.asyncio
async def test_existing_option_without_is_active_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-2", "+919811225502")
        product = await _pie(client, headers)
        options = _full(product)
        del options[1]["is_active"]

        res = await _patch(client, headers, product, options)

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "selling_option_state_required"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["version"] == product["version"]


@pytest.mark.asyncio
async def test_omitting_an_existing_option_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-3", "+919811225503")
        product = await _pie(client, headers)

        res = await _patch(client, headers, product, _full(product)[:2])

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "selling_options_incomplete"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert len(current["selling_options"]) == 3
        assert current["version"] == product["version"]


@pytest.mark.asyncio
async def test_disabling_every_option_changes_nothing() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-4", "+919811225504")
        product = await _pie(client, headers)
        everything_off = [
            _as_input(o, is_active=False, price_paise=o["price_paise"] + 1)
            for o in product["selling_options"]
        ]

        res = await _patch(client, headers, product, everything_off)

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_selling_option"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["version"] == product["version"]
        assert [o["price_paise"] for o in current["selling_options"]] == [
            o["price_paise"] for o in product["selling_options"]
        ]
        assert all(o["is_active"] for o in current["selling_options"])


@pytest.mark.asyncio
async def test_several_edits_and_toggles_are_one_atomic_update() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-5", "+919811225505")
        product = await _pie(client, headers)

        res = await _patch(
            client,
            headers,
            product,
            _full(
                product,
                **{
                    "Single pie": {"price_paise": 1600},
                    "Box of 12": {"label": "Box of twelve"},
                    "Box of 24": {"is_active": False},
                },
            ),
        )

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["version"] == product["version"] + 1
        by_id = {o["id"]: o for o in body["selling_options"]}
        ids = {o["label"]: o["id"] for o in product["selling_options"]}
        assert by_id[ids["Single pie"]]["price_paise"] == 1600
        assert by_id[ids["Box of 12"]]["label"] == "Box of twelve"
        assert by_id[ids["Box of 24"]]["is_active"] is False


@pytest.mark.asyncio
async def test_inactive_option_can_be_edited_while_staying_inactive() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-6", "+919811225506")
        product = await _pie(client, headers)
        off = (
            await _patch(
                client, headers, product, _full(product, **{"Box of 24": {"is_active": False}})
            )
        ).json()

        res = await _patch(
            client,
            headers,
            off,
            _full(off, **{"Box of 24": {"price_paise": 29000, "is_active": False}}),
        )

        assert res.status_code == 200, res.text
        box24 = next(o for o in res.json()["selling_options"] if o["label"] == "Box of 24")
        assert box24["price_paise"] == 29000
        assert box24["is_active"] is False


@pytest.mark.asyncio
async def test_new_option_must_be_active() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-7", "+919811225507")
        product = await _pie(client, headers)
        options = _full(product) + [
            {
                "label": "Case of 48",
                "base_units_per_input_unit": 48,
                "price_paise": 58000,
                "priced_base_quantity": 48,
                "kind": "fixed",
                "is_active": False,
            }
        ]

        res = await _patch(client, headers, product, options)

        assert res.status_code == 422
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert len(current["selling_options"]) == 3


@pytest.mark.asyncio
async def test_new_option_without_is_active_is_created_active() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-8", "+919811225508")
        product = await _pie(client, headers)
        options = _full(product) + [
            {
                "label": "Case of 48",
                "base_units_per_input_unit": 48,
                "price_paise": 58000,
                "priced_base_quantity": 48,
                "kind": "fixed",
            }
        ]

        res = await _patch(client, headers, product, options)

        assert res.status_code == 200, res.text
        added = next(o for o in res.json()["selling_options"] if o["label"] == "Case of 48")
        assert added["is_active"] is True


@pytest.mark.asyncio
async def test_inactive_option_keeps_barcode_ownership_and_cannot_be_sold() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-9", "+919811225509")
        product = await _pie(client, headers)
        box = next(o for o in product["selling_options"] if o["label"] == "Box of 12")
        await _patch(
            client, headers, product, _full(product, **{"Box of 12": {"is_active": False}})
        )

        claim = await client.post(
            "/api/v1/products",
            headers={**headers, **_key()},
            json={
                "name": "Other",
                "barcode": box["barcode"],
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 100,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        bill = (await client.post("/api/v1/bills", headers={**headers, **_key()})).json()
        sale = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={**headers, "If-Match": '"1"', **_key()},
            json={"selling_option_id": box["id"], "base_quantity": 12},
        )

        assert claim.status_code == 409
        assert claim.json()["error"]["code"] == "duplicate_barcode"
        assert sale.status_code == 409
        assert sale.json()["error"]["code"] == "selling_option_inactive"


@pytest.mark.asyncio
async def test_stale_version_changes_nothing() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-10", "+919811225510")
        product = await _pie(client, headers)

        res = await _patch(
            client,
            headers,
            product,
            _full(product, **{"Box of 24": {"is_active": False}}),
            version=product["version"] + 3,
        )

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "version_conflict"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert all(o["is_active"] for o in current["selling_options"])


@pytest.mark.asyncio
async def test_create_rejects_inactive_option() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "opt-owner-11", "+919811225511")

        res = await client.post(
            "/api/v1/products",
            headers={**headers, **_key()},
            json={
                "name": "Gum",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 100,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                        "is_active": False,
                    }
                ],
            },
        )

        assert res.status_code == 422
