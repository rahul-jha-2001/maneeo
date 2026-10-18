"""Idempotency, conflict and rollback tests for draft sync (Task 3, step 2)."""

import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select

from src.billing.draft_commands import DraftCommandService
from src.billing.draft_sync_models import BillDraftOperation
from src.billing.models import Bill
from src.main import app
from src.shared.database import async_session_factory
from tests.draft_sync_helpers import bootstrap_store, create_product, operation, push


async def _receipt_count(bill_id: uuid.UUID) -> int:
    async with async_session_factory() as session:
        return (
            await session.scalar(
                select(func.count())
                .select_from(BillDraftOperation)
                .where(BillDraftOperation.bill_id == bill_id)
            )
            or 0
        )


@pytest.mark.asyncio
async def test_identical_retry_returns_duplicate_without_double_apply() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-retry", "+919876500201")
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
        ]

        first = await push(client, headers, device_id, operations)
        assert first.status_code == 200, first.text
        assert [r["status"] for r in first.json()["results"]] == ["applied", "applied"]

        retry = await push(client, headers, device_id, operations)
        assert retry.status_code == 200, retry.text
        results = retry.json()["results"]
        assert [r["status"] for r in results] == ["duplicate", "duplicate"]
        assert [r["server_version"] for r in results] == [1, 2]
        assert results[0]["bill"] == {"id": str(bill_id), "number": 1, "version": 1}
        assert results[1]["bill"] == {"id": str(bill_id), "number": 1, "version": 2}

        async with async_session_factory() as session:
            bill = await session.get(Bill, bill_id)
            assert bill is not None
            assert bill.version == 2
            assert bill.total_paise == 15000

        # The retry created no new receipts; quantities were not applied twice.
        assert await _receipt_count(bill_id) == 2


@pytest.mark.asyncio
async def test_operation_id_reuse_with_changed_payload_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-opid", "+919876500202")
        product_id, option_id = await create_product(client, headers)
        device_id = uuid.uuid4()
        bill_id = uuid.uuid4()
        create_op_id = uuid.uuid4()

        create_op = operation(
            "create",
            operation_id=create_op_id,
            bill_id=bill_id,
            device_id=device_id,
            device_sequence=1,
            payload={},
        )
        first = await push(client, headers, device_id, [create_op])
        assert first.status_code == 200, first.text
        assert first.json()["results"][0]["status"] == "applied"

        # Same operation id, different content: reuse is rejected, not replayed.
        changed = operation(
            "add_line",
            operation_id=create_op_id,
            bill_id=bill_id,
            device_id=device_id,
            device_sequence=2,
            base_version=1,
            payload={
                "line_id": str(uuid.uuid4()),
                "product_id": str(product_id),
                "selling_option_id": str(option_id),
                "base_quantity": 1000,
            },
        )
        second = await push(client, headers, device_id, [changed])
        assert second.status_code == 200, second.text
        result = second.json()["results"][0]
        assert result["status"] == "rejected"
        assert result["error"]["code"] == "operation_id_reused"

        async with async_session_factory() as session:
            bill = await session.get(Bill, bill_id)
            assert bill is not None
            assert bill.version == 1
            assert bill.lines == []


@pytest.mark.asyncio
async def test_device_sequence_already_spent_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-seq", "+919876500203")
        device_id = uuid.uuid4()
        bill_one = uuid.uuid4()
        bill_two = uuid.uuid4()

        first = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_one,
                    device_id=device_id,
                    device_sequence=1,
                    payload={},
                )
            ],
        )
        assert first.status_code == 200, first.text
        assert first.json()["results"][0]["status"] == "applied"

        # A different operation id reusing the spent sequence is rejected.
        second = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_two,
                    device_id=device_id,
                    device_sequence=1,
                    payload={},
                )
            ],
        )
        assert second.status_code == 200, second.text
        result = second.json()["results"][0]
        assert result["status"] == "rejected"
        assert result["error"]["code"] == "device_sequence_reused"

        async with async_session_factory() as session:
            assert await session.get(Bill, bill_two) is None


@pytest.mark.asyncio
async def test_stale_base_version_returns_conflict_and_preserves_server_bill() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-stale", "+919876500204")
        product_id, option_id = await create_product(client, headers)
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
                    payload={},
                )
            ],
        )
        assert create_res.status_code == 200, create_res.text

        stale = await push(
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
                    base_version=9,
                    payload={
                        "line_id": str(uuid.uuid4()),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                )
            ],
        )
        assert stale.status_code == 200, stale.text
        result = stale.json()["results"][0]
        assert result["status"] == "conflict"
        assert result["error"]["code"] == "version_conflict"
        assert result["bill"] == {"id": str(bill_id), "number": 1, "version": 1}

        async with async_session_factory() as session:
            bill = await session.get(Bill, bill_id)
            assert bill is not None
            assert bill.version == 1
            assert bill.lines == []

        # The correct base version still applies afterwards.
        ok = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device_id,
                    device_sequence=3,
                    base_version=1,
                    payload={
                        "line_id": str(uuid.uuid4()),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                )
            ],
        )
        assert ok.status_code == 200, ok.text
        assert ok.json()["results"][0]["status"] == "applied"


@pytest.mark.asyncio
async def test_foreign_device_returns_conflict_and_preserves_server_bill() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-foreign", "+919876500205")
        product_id, option_id = await create_product(client, headers)
        owner_device = uuid.uuid4()
        other_device = uuid.uuid4()
        bill_id = uuid.uuid4()

        create_res = await push(
            client,
            headers,
            owner_device,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=owner_device,
                    device_sequence=1,
                    payload={},
                )
            ],
        )
        assert create_res.status_code == 200, create_res.text

        foreign = await push(
            client,
            headers,
            other_device,
            [
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=other_device,
                    device_sequence=1,
                    base_version=1,
                    payload={
                        "line_id": str(uuid.uuid4()),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                )
            ],
        )
        assert foreign.status_code == 200, foreign.text
        result = foreign.json()["results"][0]
        assert result["status"] == "conflict"
        assert result["error"]["code"] == "draft_owned_by_another_device"

        async with async_session_factory() as session:
            bill = await session.get(Bill, bill_id)
            assert bill is not None
            assert bill.version == 1
            assert bill.lines == []
            assert bill.owner_device_id == owner_device


@pytest.mark.asyncio
async def test_failure_blocks_later_same_draft_but_not_unrelated_draft() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-block", "+919876500206")
        product_id, option_id = await create_product(client, headers)
        device_id = uuid.uuid4()
        draft_a = uuid.uuid4()
        draft_b = uuid.uuid4()

        setup = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=draft_a,
                    device_id=device_id,
                    device_sequence=1,
                    payload={},
                ),
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=draft_b,
                    device_id=device_id,
                    device_sequence=2,
                    payload={},
                ),
            ],
        )
        assert setup.status_code == 200, setup.text

        mixed = await push(
            client,
            headers,
            device_id,
            [
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=draft_a,
                    device_id=device_id,
                    device_sequence=3,
                    base_version=1,
                    payload={
                        "line_id": str(uuid.uuid4()),
                        "product_id": str(product_id),
                        "selling_option_id": str(uuid.uuid4()),
                        "base_quantity": 1000,
                    },
                ),
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=draft_a,
                    device_id=device_id,
                    device_sequence=4,
                    base_version=1,
                    payload={
                        "line_id": str(uuid.uuid4()),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                ),
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=draft_b,
                    device_id=device_id,
                    device_sequence=5,
                    base_version=1,
                    payload={
                        "line_id": str(uuid.uuid4()),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 500,
                    },
                ),
            ],
        )
        assert mixed.status_code == 200, mixed.text
        results = mixed.json()["results"]
        assert [r["status"] for r in results] == ["rejected", "rejected", "applied"]
        assert results[1]["error"]["code"] == "draft_sync_blocked"

        async with async_session_factory() as session:
            bill_a = await session.get(Bill, draft_a)
            assert bill_a is not None
            assert bill_a.lines == []
            bill_b = await session.get(Bill, draft_b)
            assert bill_b is not None
            assert len(bill_b.lines) == 1
            assert bill_b.total_paise == 7500


@pytest.mark.asyncio
async def test_infrastructure_failure_rolls_back_whole_batch(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, "sync-infra", "+919876500207")
        product_id, option_id = await create_product(client, headers)
        device_id = uuid.uuid4()
        bill_id = uuid.uuid4()
        create_op_id = uuid.uuid4()
        add_op_id = uuid.uuid4()

        async def boom(*args: object, **kwargs: object) -> None:
            raise RuntimeError("injected infrastructure failure")

        monkeypatch.setattr(DraftCommandService, "add_line", boom)

        operations = [
            operation(
                "create",
                operation_id=create_op_id,
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=1,
                payload={},
            ),
            operation(
                "add_line",
                operation_id=add_op_id,
                bill_id=bill_id,
                device_id=device_id,
                device_sequence=2,
                base_version=1,
                payload={
                    "line_id": str(uuid.uuid4()),
                    "product_id": str(product_id),
                    "selling_option_id": str(option_id),
                    "base_quantity": 1000,
                },
            ),
        ]

        res = await push(client, headers, device_id, operations)
        assert res.status_code == 500
        assert res.json()["error"]["code"] == "internal_error"

        async with async_session_factory() as session:
            assert await session.get(Bill, bill_id) is None
            receipts = (
                await session.scalars(
                    select(BillDraftOperation.operation_id).where(
                        BillDraftOperation.operation_id.in_([create_op_id, add_op_id])
                    )
                )
            ).all()
            assert receipts == []
