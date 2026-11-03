"""Shared helpers for draft-sync tests."""

import uuid
from datetime import UTC, datetime
from typing import Any

from httpx import AsyncClient, Response

from tests.conftest import bootstrap_test_store


async def bootstrap_store(
    client: AsyncClient,
    uid: str,
    phone: str = "+919876500001",
) -> tuple[str, str, dict[str, str]]:
    return await bootstrap_test_store(
        client=client,
        uid=uid,
        phone=phone,
        store_name=f"Store {uid}",
    )


async def create_product(
    client: AsyncClient,
    headers: dict[str, str],
    *,
    name: str = "Sync Product",
    base_unit: str = "gram",
    units_per_input: int = 1000,
    price_paise: int = 15000,
    kind: str = "measured",
    cost_price_paise: int = 10000,
    cost_basis_base_quantity: int | None = None,
    opening_stock: int = 100000,
) -> tuple[uuid.UUID, uuid.UUID]:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": name,
            "base_unit": base_unit,
            "cost_price_paise": cost_price_paise,
            "cost_basis_base_quantity": cost_basis_base_quantity,
            "default_selling_price_paise": price_paise,
            "opening_stock_base_quantity": opening_stock,
            "selling_options": [
                {
                    "label": f"{units_per_input} {base_unit}",
                    "base_units_per_input_unit": units_per_input,
                    "price_paise": price_paise,
                    "priced_base_quantity": units_per_input,
                    "kind": kind,
                }
            ],
        },
    )
    assert res.status_code == 201, res.text
    data = res.json()
    return uuid.UUID(data["id"]), uuid.UUID(data["selling_options"][0]["id"])


def operation(
    op_type: str,
    *,
    operation_id: uuid.UUID,
    bill_id: uuid.UUID,
    device_id: uuid.UUID,
    device_sequence: int,
    payload: dict[str, Any],
    base_version: int | None = None,
) -> dict[str, Any]:
    op: dict[str, Any] = {
        "type": op_type,
        "operation_id": str(operation_id),
        "bill_id": str(bill_id),
        "device_id": str(device_id),
        "device_sequence": device_sequence,
        "occurred_at": datetime.now(UTC).isoformat(),
        "payload": payload,
    }
    if base_version is not None:
        op["base_version"] = base_version
    return op


async def push(
    client: AsyncClient,
    headers: dict[str, str],
    device_id: uuid.UUID,
    operations: list[dict[str, Any]],
) -> Response:
    return await client.post(
        "/api/v1/bills/draft-sync",
        headers={**headers, "X-Device-ID": str(device_id)},
        json={"operations": operations},
    )
