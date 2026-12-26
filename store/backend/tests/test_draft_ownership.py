"""Ownership-transfer and checkout-guard contract tests (Task 4)."""

import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from src.billing.models import Bill
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product, operation, push


async def _get_bill(bill_id: uuid.UUID) -> Bill:
    async with async_session_factory() as session:
        bill = await session.scalar(select(Bill).where(Bill.id == bill_id))
        assert bill is not None
        return bill


async def _join_store_as_inventory_staff(
    client: AsyncClient,
    owner_headers: dict[str, str],
    store_id: str,
    uid: str,
    phone: str,
) -> dict[str, str]:
    token = f"fake-token:{uid}:{phone}"
    boot = await client.post(
        "/api/v1/auth/bootstrap",
        headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
        json={"display_name": "Inventory Staff"},
    )
    assert boot.status_code == 200, boot.text

    join = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
    assert join.status_code == 200, join.text
    join_code = join.json()["join_code"]

    request = await client.post(
        "/api/v1/store-access-requests",
        headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
        json={"join_code": join_code},
    )
    assert request.status_code == 201, request.text
    request_body = request.json()

    approve = await client.post(
        f"/api/v1/stores/current/access-requests/{request_body['id']}/approve",
        headers={
            **owner_headers,
            "If-Match": f'"{request_body["version"]}"',
            "Idempotency-Key": str(uuid.uuid4()),
        },
        json={"role_codes": ["inventory"]},
    )
    assert approve.status_code == 200, approve.text

    return {"Authorization": f"Bearer {token}", "X-Store-ID": store_id}


@pytest.mark.asyncio
async def test_transfer_owner_device_lifecycle() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="transfer-owner",
            phone="+919700100001",
            store_name="Transfer Store",
        )
        product_id, option_id = await create_product(client, headers)

        device_a = uuid.uuid4()
        device_b = uuid.uuid4()
        bill_id = uuid.uuid4()
        line_id = uuid.uuid4()

        # Build a device-owned, synchronized draft through the batch endpoint so
        # the bill has a non-null last_device_sequence before transfer.
        sync = await push(
            client,
            headers,
            device_a,
            [
                operation(
                    "create",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device_a,
                    device_sequence=1,
                    payload={"display_name": "Handoff order"},
                ),
                operation(
                    "add_line",
                    operation_id=uuid.uuid4(),
                    bill_id=bill_id,
                    device_id=device_a,
                    device_sequence=2,
                    base_version=1,
                    payload={
                        "line_id": str(line_id),
                        "product_id": str(product_id),
                        "selling_option_id": str(option_id),
                        "base_quantity": 1000,
                    },
                ),
            ],
        )
        assert sync.status_code == 200, sync.text
        assert [r["status"] for r in sync.json()["results"]] == ["applied", "applied"]

        before = await _get_bill(bill_id)
        assert before.owner_device_id == device_a
        assert before.last_device_sequence == 2
        assert before.version == 2

        key = str(uuid.uuid4())
        transfer = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": key},
            json={"device_id": str(device_b)},
        )
        assert transfer.status_code == 200, transfer.text
        body = transfer.json()
        assert transfer.headers["ETag"] == '"3"'
        assert body["id"] == str(bill_id)
        assert body["status"] == "draft"
        assert body["version"] == 3
        assert len(body["lines"]) == 1
        assert body["total_paise"] == 15000

        after = await _get_bill(bill_id)
        assert after.owner_device_id == device_b
        # The new owner starts with a clean synchronization sequence.
        assert after.last_device_sequence is None
        assert after.version == 3

        # Identical retry returns the stored response without double-incrementing.
        replay = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": key},
            json={"device_id": str(device_b)},
        )
        assert replay.status_code == 200
        assert replay.json() == body

        # A fresh key with a stale If-Match is an exact-precondition failure.
        stale = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"device_id": str(device_a)},
        )
        assert stale.status_code == 409
        assert stale.json()["error"]["code"] == "version_conflict"
        assert stale.json()["error"]["details"]["current_version"] == 3

        # Preconditions are mandatory.
        missing_match = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"device_id": str(device_a)},
        )
        assert missing_match.status_code == 428
        assert missing_match.json()["error"]["code"] == "precondition_required"

        missing_key = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={**headers, "If-Match": '"3"'},
            json={"device_id": str(device_a)},
        )
        assert missing_key.status_code == 400
        assert missing_key.json()["error"]["code"] == "idempotency_key_required"

        # Device transfer no longer changes authorization: the same user can
        # continue from either installation.
        former_owner = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={
                **headers,
                "If-Match": '"3"',
                "Idempotency-Key": str(uuid.uuid4()),
                "X-Device-ID": str(device_a),
            },
            json={"display_name": "Should not apply"},
        )
        assert former_owner.status_code == 200, former_owner.text
        assert former_owner.json()["display_name"] == "Should not apply"


@pytest.mark.asyncio
async def test_transfer_owner_device_is_draft_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="transfer-draft-only",
            phone="+919700100002",
            store_name="Draft Only Store",
        )
        _, option_id = await create_product(client, headers)

        async def new_draft_with_line() -> tuple[str, int]:
            created = await client.post(
                "/api/v1/bills",
                headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            )
            assert created.status_code == 201
            draft = created.json()
            line = await client.post(
                f"/api/v1/bills/{draft['id']}/lines",
                headers={
                    **headers,
                    "If-Match": f'"{draft["version"]}"',
                    "Idempotency-Key": str(uuid.uuid4()),
                },
                json={"selling_option_id": str(option_id), "base_quantity": 1000},
            )
            assert line.status_code == 200
            return line.json()["id"], line.json()["version"]

        target = uuid.uuid4()

        # Completed bill refuses transfer.
        completed_id, completed_version = await new_draft_with_line()
        completed = await client.post(
            f"/api/v1/bills/{completed_id}/checkout",
            headers={
                **headers,
                "If-Match": f'"{completed_version}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"method": "cash", "amount_tendered_paise": 15000},
        )
        assert completed.status_code == 200, completed.text
        refuse_completed = await client.put(
            f"/api/v1/bills/{completed_id}/owner-device",
            headers={
                **headers,
                "If-Match": f'"{completed.json()["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"device_id": str(target)},
        )
        assert refuse_completed.status_code == 409
        assert refuse_completed.json()["error"]["code"] == "bill_not_draft"

        # Cancelled bill refuses transfer.
        cancelled_id, cancelled_version = await new_draft_with_line()
        cancelled = await client.post(
            f"/api/v1/bills/{cancelled_id}/cancel",
            headers={
                **headers,
                "If-Match": f'"{cancelled_version}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert cancelled.status_code == 200, cancelled.text
        refuse_cancelled = await client.put(
            f"/api/v1/bills/{cancelled_id}/owner-device",
            headers={
                **headers,
                "If-Match": f'"{cancelled.json()["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"device_id": str(target)},
        )
        assert refuse_cancelled.status_code == 409
        assert refuse_cancelled.json()["error"]["code"] == "bill_not_draft"

        # Neither refusal changed the persisted bill.
        assert (await _get_bill(uuid.UUID(cancelled_id))).status == "cancelled"
        assert (await _get_bill(uuid.UUID(completed_id))).status == "completed"


@pytest.mark.asyncio
async def test_transfer_owner_device_requires_permission_and_matching_tenant() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="transfer-perm-owner",
            phone="+919700100003",
            store_name="Permission Store",
        )

        created = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert created.status_code == 201
        bill_id = created.json()["id"]
        version = created.json()["version"]

        # A member without billing.update cannot transfer.
        staff_headers = await _join_store_as_inventory_staff(
            client, headers, store_id, "transfer-inventory", "+919700100004"
        )
        denied = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={
                **staff_headers,
                "If-Match": f'"{version}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"device_id": str(uuid.uuid4())},
        )
        assert denied.status_code == 403
        assert denied.json()["error"]["code"] == "permission_denied"

        # A bill from another tenant is invisible even to a privileged caller.
        _, _, other_headers = await bootstrap_test_store(
            client=client,
            uid="transfer-other-owner",
            phone="+919700100005",
            store_name="Other Store",
        )
        foreign = await client.put(
            f"/api/v1/bills/{bill_id}/owner-device",
            headers={
                **other_headers,
                "If-Match": f'"{version}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"device_id": str(uuid.uuid4())},
        )
        assert foreign.status_code == 404
        assert foreign.json()["error"]["code"] == "not_found"

        # The owner's bill is untouched by either rejection.
        persisted = await _get_bill(uuid.UUID(bill_id))
        assert persisted.owner_device_id is None
        assert persisted.version == version
