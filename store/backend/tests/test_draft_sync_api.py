"""HTTP contract tests for POST /api/v1/bills/draft-sync (Task 3, step 1)."""

import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from pydantic import ValidationError
from sqlalchemy import update

from src.billing.draft_sync_schemas import DraftSyncRequest
from src.billing.draft_sync_service import OPERATION_PERMISSION
from src.billing.models import Bill
from src.catalog.models import SellingOption
from src.main import app
from src.shared.database import async_session_factory
from tests.draft_sync_helpers import bootstrap_store, create_product, operation, push


@pytest.mark.asyncio
async def test_draft_sync_applies_full_ordered_batch() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-lifecycle", "+919876500101")
        product_id, option_id = await create_product(client, headers)

        device_id = uuid.uuid4()
        bill_id = uuid.uuid4()
        line_a = uuid.uuid4()
        line_b = uuid.uuid4()

        operations = [
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=1,
                payload={"display_name": "Offline order"},
            ),
            operation(
                "add_line",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=2,
                base_version=1,
                payload={
                    "line_id": str(line_a),
                    "product_id": str(product_id),
                    "selling_option_id": str(option_id),
                    "base_quantity": 1500,
                },
            ),
            operation(
                "change_quantity",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=3,
                base_version=2,
                payload={"line_id": str(line_a), "base_quantity": 2000},
            ),
            operation(
                "remove_line",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=4,
                base_version=3,
                payload={"line_id": str(line_a)},
            ),
            operation(
                "add_line",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=5,
                base_version=4,
                payload={
                    "line_id": str(line_b),
                    "product_id": str(product_id),
                    "selling_option_id": str(option_id),
                    "base_quantity": 1000,
                },
            ),
            operation(
                "rename",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=6,
                base_version=5,
                payload={"display_name": "Renamed"},
            ),
        ]

        res = await push(client, headers, device_id, operations)
        assert res.status_code == 200, res.text
        body = res.json()
        assert "server_time" in body
        assert [r["status"] for r in body["results"]] == ["applied"] * 6
        assert [r["server_version"] for r in body["results"]] == [1, 2, 3, 4, 5, 6]
        assert body["results"][0]["bill"] == {"id": str(bill_id), "number": 1, "version": 1}
        assert body["results"][-1]["bill"] == {"id": str(bill_id), "number": 1, "version": 6}
        assert all(r["error"] is None for r in body["results"])

        fetched = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert fetched.status_code == 200
        bill = fetched.json()
        assert bill["status"] == "draft"
        assert bill["version"] == 6
        assert bill["display_name"] == "Renamed"
        assert bill["total_paise"] == 15000
        assert bill["owner_device_id"] == str(device_id)
        assert bill["last_device_sequence"] == 6
        assert len(bill["lines"]) == 1
        assert bill["lines"][0]["id"] == str(line_b)

        async with async_session_factory() as session:
            row = await session.get(Bill, bill_id)
            assert row is not None
            assert row.owner_device_id == device_id
            assert row.last_device_sequence == 6


@pytest.mark.asyncio
async def test_cancel_blocks_later_operations_for_same_draft() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-cancel", "+919876500102")
        product_id, option_id = await create_product(client, headers)
        device_id = uuid.uuid4()
        bill_id = uuid.uuid4()
        line_id = uuid.uuid4()

        operations = [
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=1,
                payload={},
            ),
            operation(
                "add_line",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=2,
                base_version=1,
                payload={
                    "line_id": str(line_id),
                    "product_id": str(product_id),
                    "selling_option_id": str(option_id),
                    "base_quantity": 1000,
                },
            ),
            operation(
                "cancel",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=3,
                base_version=2,
                payload={},
            ),
            operation(
                "add_line",
                operation_id=uuid.uuid4(),
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=4,
                base_version=3,
                payload={
                    "line_id": str(uuid.uuid4()),
                    "product_id": str(product_id),
                    "selling_option_id": str(option_id),
                    "base_quantity": 500,
                },
            ),
        ]

        res = await push(client, headers, device_id, operations)
        assert res.status_code == 200, res.text
        results = res.json()["results"]
        assert [r["status"] for r in results] == ["applied", "applied", "applied", "rejected"]
        assert results[3]["error"]["code"] == "draft_sync_blocked"

        async with async_session_factory() as session:
            row = await session.get(Bill, bill_id)
            assert row is not None
            assert row.status == "cancelled"
            assert row.version == 3
            assert row.total_paise == 15000


@pytest.mark.asyncio
async def test_draft_sync_uses_authoritative_option_price() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-price", "+919876500103")
        product_id, option_id = await create_product(client, headers, price_paise=15000)
        device_id = uuid.uuid4()
        bill_id = uuid.uuid4()

        create_res = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device_id,
                    device_sequence=1,
                    payload={"display_name": None},
                )
            ],
        )
        assert create_res.status_code == 200, create_res.text

        async with async_session_factory() as session:
            await session.execute(
                update(SellingOption).where(SellingOption.id == option_id).values(price_paise=20000)
            )
            await session.commit()

        line_id = uuid.uuid4()
        add_res = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device_id,
                    device_sequence=2,
                    base_version=1,
                    payload={
                        "line_id": str(line_id),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                )
            ],
        )
        assert add_res.status_code == 200, add_res.text
        assert add_res.json()["results"][0]["status"] == "applied"

        fetched = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        line = fetched.json()["lines"][0]
        assert line["unit_price_paise"] == 20000
        assert line["line_total_paise"] == 20000


@pytest.mark.asyncio
async def test_draft_sync_requires_device_header() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-header", "+919876500104")
        device_id = uuid.uuid4()
        operations = [
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=uuid.uuid4(),
                device_id=device_id,
                device_sequence=1,
                payload={},
            )
        ]
        res = await client.post(
            "/api/v1/bills/draft-sync",
            headers=headers,
            json={"operations": operations},
        )
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_envelope_rejects_mixed_device_ids() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-mixed", "+919876500105")
        device_a = uuid.uuid4()
        device_b = uuid.uuid4()
        operations = [
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=uuid.uuid4(),
                device_id=device_a,
                device_sequence=1,
                payload={},
            ),
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=uuid.uuid4(),
                device_id=device_b,
                device_sequence=2,
                payload={},
            ),
        ]
        res = await push(client, headers, device_a, operations)
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "mixed_device_ids"


@pytest.mark.asyncio
async def test_envelope_rejects_device_header_mismatch() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-mismatch", "+919876500106")
        device_a = uuid.uuid4()
        device_b = uuid.uuid4()
        operations = [
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=uuid.uuid4(),
                device_id=device_a,
                device_sequence=1,
                payload={},
            )
        ]
        res = await push(client, headers, device_b, operations)
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "device_id_mismatch"


@pytest.mark.asyncio
async def test_envelope_rejects_non_increasing_sequences() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-order", "+919876500107")
        device_id = uuid.uuid4()
        operations = [
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=uuid.uuid4(),
                device_id=device_id,
                device_sequence=2,
                payload={},
            ),
            operation(
                "create",
                operation_id=uuid.uuid4(),
                bill_id=uuid.uuid4(),
                device_id=device_id,
                device_sequence=1,
                payload={},
            ),
        ]
        res = await push(client, headers, device_id, operations)
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "non_increasing_device_sequence"


def test_batch_bounds_and_payload_discrimination() -> None:
    device_id = uuid.uuid4()
    bill_id = uuid.uuid4()

    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": []})

    create = operation(
        "create",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        payload={},
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [create] * 101})

    parsed = DraftSyncRequest.model_validate({"operations": [create]})
    assert parsed.operations[0].type == "create"


def test_operation_payload_rules() -> None:
    device_id = uuid.uuid4()
    bill_id = uuid.uuid4()
    line_id = uuid.uuid4()

    # create must not carry a base_version and add_line must carry one.
    create_with_base = operation(
        "create",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        payload={},
        base_version=1,
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [create_with_base]})

    add_line_without_base = operation(
        "add_line",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        payload={
            "line_id": str(line_id),
            "product_id": str(uuid.uuid4()),
            "selling_option_id": str(uuid.uuid4()),
            "base_quantity": 1000,
        },
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [add_line_without_base]})

    # change_quantity requires a positive quantity.
    zero_quantity = operation(
        "change_quantity",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        base_version=2,
        payload={"line_id": str(line_id), "base_quantity": 0},
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [zero_quantity]})

    # remove_line requires a line_id.
    missing_line = operation(
        "remove_line",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        base_version=2,
        payload={},
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [missing_line]})

    # Unknown type and extra payload keys are rejected.
    unknown = operation(
        "explode",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        base_version=2,
        payload={},
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [unknown]})

    extra = operation(
        "add_line",
        operation_id=uuid.uuid4(),
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
        base_version=2,
        payload={
            "line_id": str(line_id),
            "product_id": str(uuid.uuid4()),
            "selling_option_id": str(uuid.uuid4()),
            "base_quantity": 1000,
            "secret": "nope",
        },
    )
    with pytest.raises(ValidationError):
        DraftSyncRequest.model_validate({"operations": [extra]})


def test_operation_permission_mapping() -> None:
    assert OPERATION_PERMISSION == {
        "create": "billing.create",
        "rename": "billing.update",
        "add_line": "billing.update",
        "change_quantity": "billing.update",
        "remove_line": "billing.update",
        "cancel": "billing.cancel",
    }
