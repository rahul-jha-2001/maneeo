import uuid
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient

from src.barcodes.catalog_models import SharedBarcodeCatalogEntry, SharedBarcodeCatalogSource
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


def _key() -> dict[str, str]:
    return {"Idempotency-Key": str(uuid.uuid4())}


async def _store(client: AsyncClient, uid: str, phone: str) -> dict[str, str]:
    _, _, headers = await bootstrap_test_store(
        client=client, uid=uid, phone=phone, store_name=f"Resolve {uid}"
    )
    return headers


async def _pie(
    client: AsyncClient, headers: dict[str, str], generic: str, box: str
) -> dict[str, Any]:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, **_key()},
        json={
            "name": "Choco Pie",
            "barcode": generic,
            "base_unit": "piece",
            "cost_price_paise": 1000,
            "default_selling_price_paise": 1500,
            "opening_stock_base_quantity": 120,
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
                    "barcode": box,
                },
            ],
        },
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


async def _resolve(client: AsyncClient, headers: dict[str, str], code: str) -> dict[str, Any]:
    res = await client.get(f"/api/v1/barcodes/resolve?code={code}", headers=headers)
    assert res.status_code == 200, res.text
    return cast(dict[str, Any], res.json())


async def _set_option_active(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    label: str,
    active: bool,
) -> dict[str, Any]:
    options = [
        {
            "id": o["id"],
            "label": o["label"],
            "base_units_per_input_unit": o["base_units_per_input_unit"],
            "price_paise": o["price_paise"],
            "priced_base_quantity": o["priced_base_quantity"],
            "sort_order": o["sort_order"],
            "kind": o["kind"],
            "is_active": active if o["label"] == label else o["is_active"],
        }
        for o in product["selling_options"]
    ]
    res = await client.patch(
        f"/api/v1/products/{product['id']}",
        headers={**headers, "If-Match": f'"{product["version"]}"', **_key()},
        json={"selling_options": options},
    )
    assert res.status_code == 200, res.text
    return cast(dict[str, Any], res.json())


async def _deactivate(
    client: AsyncClient, headers: dict[str, str], product: dict[str, Any]
) -> dict[str, Any]:
    res = await client.post(
        f"/api/v1/products/{product['id']}/deactivate",
        headers={**headers, "If-Match": f'"{product["version"]}"', **_key()},
    )
    assert res.status_code == 200, res.text
    return cast(dict[str, Any], res.json())


@pytest.mark.asyncio
async def test_inactive_product_generic_code_is_reported_not_unknown() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "ires-owner-1", "+919811226601")
        product = await _pie(client, headers, "890900000001", "890900000002")
        await _deactivate(client, headers, product)

        data = await _resolve(client, headers, "890900000001")

        assert data["resolution"] == "inactive_product"
        assert data["product"]["id"] == product["id"]
        assert data["product"]["is_active"] is False
        assert "selling_option_id" not in data


@pytest.mark.asyncio
async def test_inactive_product_exact_pack_code_is_reported_as_inactive_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "ires-owner-2", "+919811226602")
        product = await _pie(client, headers, "890900000011", "890900000012")
        await _deactivate(client, headers, product)

        data = await _resolve(client, headers, "890900000012")

        assert data["resolution"] == "inactive_product"
        assert data["product"]["id"] == product["id"]


@pytest.mark.asyncio
async def test_inactive_exact_option_is_reported_without_falling_back() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "ires-owner-3", "+919811226603")
        product = await _pie(client, headers, "890900000021", "890900000022")
        box = next(o for o in product["selling_options"] if o["label"] == "Box of 12")
        await _set_option_active(client, headers, product, "Box of 12", False)

        data = await _resolve(client, headers, "890900000022")

        assert data["resolution"] == "inactive_option"
        assert data["selling_option_id"] == box["id"]
        assert data["product"]["id"] == product["id"]
        assert data["product"]["is_active"] is True
        generic = await _resolve(client, headers, "890900000021")
        assert generic["resolution"] == "store_assignment"
        assert generic["selling_option_id"] is None


@pytest.mark.asyncio
async def test_reactivated_option_and_restored_product_resolve_again() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "ires-owner-4", "+919811226604")
        product = await _pie(client, headers, "890900000031", "890900000032")
        box = next(o for o in product["selling_options"] if o["label"] == "Box of 12")
        off = await _set_option_active(client, headers, product, "Box of 12", False)
        on = await _set_option_active(client, headers, off, "Box of 12", True)

        again = await _resolve(client, headers, "890900000032")
        assert again["resolution"] == "store_assignment"
        assert again["selling_option_id"] == box["id"]

        inactive = await _deactivate(client, headers, on)
        restored = await client.post(
            f"/api/v1/products/{product['id']}/restore",
            headers={**headers, "If-Match": f'"{inactive["version"]}"', **_key()},
        )
        assert restored.status_code == 200
        back = await _resolve(client, headers, "890900000031")
        assert back["resolution"] == "store_assignment"
        assert back["product"]["id"] == product["id"]


@pytest.mark.asyncio
async def test_inactive_ownership_wins_over_shared_catalogue() -> None:
    code = "890900000041"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "ires-owner-5", "+919811226605")
        product = await _pie(client, headers, code, "890900000042")
        await _deactivate(client, headers, product)
        async with async_session_factory() as db:
            db.add(
                SharedBarcodeCatalogSource(
                    key="src_ires_5",
                    display_name="Source",
                    licence_name="Open",
                    permitted_use="approved",
                )
            )
            db.add(
                SharedBarcodeCatalogEntry(
                    id=uuid.uuid4(),
                    code=code,
                    suggested_name="Catalogue Pie",
                    source_key="src_ires_5",
                    confidence="high",
                    status="active",
                )
            )
            await db.commit()

        data = await _resolve(client, headers, code)

        assert data["resolution"] == "inactive_product"


@pytest.mark.asyncio
async def test_other_store_does_not_see_inactive_ownership() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner = await _store(client, "ires-owner-6", "+919811226606")
        stranger = await _store(client, "ires-owner-7", "+919811226607")
        product = await _pie(client, owner, "890900000051", "890900000052")
        await _deactivate(client, owner, product)

        data = await _resolve(client, stranger, "890900000051")

        assert data == {"resolution": "unknown"}
