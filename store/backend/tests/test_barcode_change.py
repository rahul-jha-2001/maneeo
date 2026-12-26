import uuid
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from src.barcodes.models import StoreBarcodeAssignment
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


def _key() -> dict[str, str]:
    return {"Idempotency-Key": str(uuid.uuid4())}


async def _store(client: AsyncClient, uid: str, phone: str) -> dict[str, str]:
    _, _, headers = await bootstrap_test_store(
        client=client, uid=uid, phone=phone, store_name=f"Change {uid}"
    )
    return headers


async def _pie(
    client: AsyncClient,
    headers: dict[str, str],
    *,
    barcode: str | None = "890700000001",
    box: str | None = "890700000002",
    name: str = "Choco Pie",
) -> dict[str, Any]:
    options: list[dict[str, Any]] = [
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
            **({"barcode": box} if box else {}),
        },
    ]
    res = await client.post(
        "/api/v1/products",
        headers={**headers, **_key()},
        json={
            "name": name,
            **({"barcode": barcode} if barcode else {}),
            "base_unit": "piece",
            "cost_price_paise": 1000,
            "default_selling_price_paise": 1500,
            "opening_stock_base_quantity": 120,
            "selling_options": options,
        },
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


def _option_inputs(product: dict[str, Any], **barcodes: str | None) -> list[dict[str, Any]]:
    return [
        {
            "id": o["id"],
            "label": o["label"],
            "base_units_per_input_unit": o["base_units_per_input_unit"],
            "price_paise": o["price_paise"],
            "priced_base_quantity": o["priced_base_quantity"],
            "sort_order": o["sort_order"],
            "kind": o["kind"],
            "is_active": o["is_active"],
            **({"barcode": barcodes[o["label"]]} if o["label"] in barcodes else {}),
        }
        for o in product["selling_options"]
    ]


async def _patch(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    body: dict[str, Any],
) -> Any:
    return await client.patch(
        f"/api/v1/products/{product['id']}",
        headers={**headers, "If-Match": f'"{product["version"]}"', **_key()},
        json=body,
    )


async def _change(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    body: dict[str, Any],
    *,
    version: int | None = None,
    key: str | None = None,
) -> Any:
    v = version if version is not None else product["version"]
    return await client.put(
        f"/api/v1/products/{product['id']}/barcode",
        headers={
            **headers,
            "If-Match": f'"{v}"',
            "Idempotency-Key": key or str(uuid.uuid4()),
        },
        json=body,
    )


async def _resolve(client: AsyncClient, headers: dict[str, str], code: str) -> dict[str, Any]:
    res = await client.get(f"/api/v1/barcodes/resolve?code={code}", headers=headers)
    return cast(dict[str, Any], res.json())


@pytest.mark.asyncio
async def test_ordinary_edit_cannot_replace_a_saved_product_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-1", "+919811228801")
        product = await _pie(client, headers)

        res = await _patch(client, headers, product, {"barcode": "890700009999"})

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "barcode_change_not_allowed"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["barcode"] == "890700000001"
        assert current["version"] == product["version"]


@pytest.mark.asyncio
async def test_ordinary_edit_cannot_clear_a_saved_product_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-2", "+919811228802")
        product = await _pie(client, headers)

        res = await _patch(client, headers, product, {"barcode": None})

        assert res.status_code == 422
        assert res.json()["error"]["code"] == "barcode_change_not_allowed"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["barcode"] == "890700000001"


@pytest.mark.asyncio
async def test_ordinary_edit_cannot_replace_or_clear_a_pack_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-3", "+919811228803")
        product = await _pie(client, headers)

        replace = await _patch(
            client,
            headers,
            product,
            {"selling_options": _option_inputs(product, **{"Box of 12": "890700009998"})},
        )
        clear = await _patch(
            client,
            headers,
            product,
            {"selling_options": _option_inputs(product, **{"Box of 12": None})},
        )

        for res in (replace, clear):
            assert res.status_code == 422
            assert res.json()["error"]["code"] == "barcode_change_not_allowed"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        box = next(o for o in current["selling_options"] if o["label"] == "Box of 12")
        assert box["barcode"] == "890700000002"


@pytest.mark.asyncio
async def test_ordinary_edit_may_resend_the_same_barcode_or_add_a_first_one() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-4", "+919811228804")
        product = await _pie(client, headers, barcode=None, box=None)

        first = await _patch(client, headers, product, {"barcode": "890700004444"})
        assert first.status_code == 200, first.text
        again = await _patch(client, headers, first.json(), {"barcode": "890700004444"})
        assert again.status_code == 200, again.text

        packed = await _patch(
            client,
            headers,
            again.json(),
            {"selling_options": _option_inputs(again.json(), **{"Box of 12": "890700005555"})},
        )
        assert packed.status_code == 200, packed.text
        box = next(o for o in packed.json()["selling_options"] if o["label"] == "Box of 12")
        assert box["barcode"] == "890700005555"


@pytest.mark.asyncio
async def test_change_barcode_replaces_atomically_and_keeps_history() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-5", "+919811228805")
        product = await _pie(client, headers)

        res = await _change(client, headers, product, {"code": "890700006666"})

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["barcode"] == "890700006666"
        assert body["version"] == product["version"] + 1
        assert res.headers["ETag"] == f'"{body["version"]}"'
        new = await _resolve(client, headers, "890700006666")
        assert new["resolution"] == "store_assignment"
        assert new["product"]["id"] == product["id"]
        old = await _resolve(client, headers, "890700000001")
        assert old == {"resolution": "unknown"}

        async with async_session_factory() as db:
            rows = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.product_id == uuid.UUID(product["id"]),
                        StoreBarcodeAssignment.selling_option_id.is_(None),
                    )
                )
            ).all()
        by_code = {r.code: r for r in rows}
        assert by_code["890700006666"].is_active is True
        retired = by_code["890700000001"]
        assert retired.is_active is False
        assert retired.deactivated_at is not None
        assert retired.deactivated_by_user_id is not None
        assert retired.deactivation_reason == "changed"


@pytest.mark.asyncio
async def test_change_barcode_can_clear_it() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-6", "+919811228806")
        product = await _pie(client, headers)

        res = await _change(client, headers, product, {"code": None})

        assert res.status_code == 200, res.text
        assert res.json()["barcode"] is None
        async with async_session_factory() as db:
            row = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.code == "890700000001",
                    StoreBarcodeAssignment.product_id == uuid.UUID(product["id"]),
                )
            )
        assert row is not None
        assert row.is_active is False
        assert row.deactivation_reason == "cleared"


@pytest.mark.asyncio
async def test_change_pack_barcode_by_option_id() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-7", "+919811228807")
        product = await _pie(client, headers)
        box = next(o for o in product["selling_options"] if o["label"] == "Box of 12")

        res = await _change(
            client, headers, product, {"code": "890700007777", "selling_option_id": box["id"]}
        )

        assert res.status_code == 200, res.text
        new_box = next(o for o in res.json()["selling_options"] if o["id"] == box["id"])
        assert new_box["barcode"] == "890700007777"
        assert new_box["version"] == box["version"] + 1
        assert res.json()["barcode"] == "890700000001"
        resolved = await _resolve(client, headers, "890700007777")
        assert resolved["selling_option_id"] == box["id"]
        assert (await _resolve(client, headers, "890700000002")) == {"resolution": "unknown"}


@pytest.mark.asyncio
async def test_change_barcode_to_a_code_owned_elsewhere_changes_nothing() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-8", "+919811228808")
        product = await _pie(client, headers)
        await _pie(client, headers, barcode="890700008888", box=None, name="Other")

        res = await _change(client, headers, product, {"code": "890700008888"})

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "duplicate_barcode"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["barcode"] == "890700000001"
        assert current["version"] == product["version"]
        assert (await _resolve(client, headers, "890700000001"))["resolution"] == "store_assignment"


@pytest.mark.asyncio
async def test_change_barcode_checks_the_version() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-9", "+919811228809")
        product = await _pie(client, headers)

        res = await _change(
            client, headers, product, {"code": "890700006667"}, version=product["version"] + 4
        )

        assert res.status_code == 409
        assert res.json()["error"]["code"] == "version_conflict"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["barcode"] == "890700000001"


@pytest.mark.asyncio
async def test_change_barcode_replay_is_idempotent_and_payload_bound() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-10", "+919811228810")
        product = await _pie(client, headers)
        key = str(uuid.uuid4())

        first = await _change(client, headers, product, {"code": "890700006668"}, key=key)
        replay = await _change(client, headers, product, {"code": "890700006668"}, key=key)
        other = await _change(client, headers, product, {"code": "890700006669"}, key=key)

        assert first.status_code == replay.status_code == 200
        assert replay.json() == first.json()
        assert other.status_code == 409
        assert other.json()["error"]["code"] == "idempotency_conflict"
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["version"] == product["version"] + 1
        assert current["barcode"] == "890700006668"


@pytest.mark.asyncio
async def test_change_barcode_rejects_measured_and_foreign_options() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-11", "+919811228811")
        rice = await client.post(
            "/api/v1/products",
            headers={**headers, **_key()},
            json={
                "name": "Rice",
                "base_unit": "gram",
                "cost_price_paise": 100,
                "default_selling_price_paise": 6000,
                "selling_options": [
                    {
                        "label": "per kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 6000,
                        "priced_base_quantity": 1000,
                        "kind": "measured",
                    }
                ],
            },
        )
        rice_body = rice.json()
        measured_id = rice_body["selling_options"][0]["id"]
        product = await _pie(client, headers)

        measured = await _change(
            client, headers, rice_body, {"code": "890700001010", "selling_option_id": measured_id}
        )
        foreign = await _change(
            client, headers, product, {"code": "890700001011", "selling_option_id": measured_id}
        )

        assert measured.status_code == 422
        assert measured.json()["error"]["code"] == "invalid_selling_option"
        assert foreign.status_code == 422
        assert foreign.json()["error"]["code"] == "invalid_selling_option"


@pytest.mark.asyncio
async def test_other_store_cannot_change_a_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner = await _store(client, "bc-owner-12", "+919811228812")
        stranger = await _store(client, "bc-owner-13", "+919811228813")
        product = await _pie(client, owner)

        res = await _change(client, stranger, product, {"code": "890700001212"})

        assert res.status_code == 404
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=owner)).json()
        assert current["barcode"] == "890700000001"


@pytest.mark.asyncio
async def test_a_changed_away_code_can_be_claimed_by_another_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        headers = await _store(client, "bc-owner-14", "+919811228814")
        product = await _pie(client, headers)
        await _change(client, headers, product, {"code": "890700001414"})

        claim = await _pie(client, headers, barcode="890700000001", box=None, name="Claimant")

        assert claim["barcode"] == "890700000001"
