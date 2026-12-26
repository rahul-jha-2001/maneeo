import base64
import json
import uuid
from datetime import UTC, datetime
from typing import Any

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import update

from src.billing.models import Bill, BillSettlement
from src.customers.models import Customer
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_billing_draft_rename_lifecycle_and_idempotency() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="workspace-owner-1",
            phone="+919811223301",
            store_name="Workspace Store 1",
        )
        _, _, other_headers = await bootstrap_test_store(
            client=client,
            uid="workspace-owner-2",
            phone="+919811223302",
            store_name="Workspace Store 2",
        )

        # 1. Create a draft bill
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft_res.status_code == 201
        bill_data = draft_res.json()
        bill_id = bill_data["id"]
        assert bill_data["version"] == 1
        assert bill_data["display_name"] is None
        orig_updated_at = bill_data["updated_at"]

        # 2. Rename bill with whitespace - should trim
        rename_key = str(uuid.uuid4())
        rename_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": rename_key},
            json={"display_name": "  Ramesh Kumar  "},
        )
        assert rename_res.status_code == 200
        renamed = rename_res.json()
        assert renamed["display_name"] == "Ramesh Kumar"
        assert renamed["version"] == 2
        assert rename_res.headers["etag"] == '"2"'
        assert renamed["updated_at"] >= orig_updated_at

        # 3. Idempotent replay of the same rename
        replay_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": rename_key},
            json={"display_name": "  Ramesh Kumar  "},
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["display_name"] == "Ramesh Kumar"
        assert replay_res.json()["version"] == 2

        # 4. Idempotency conflict with same key but different body
        conflict_key_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": rename_key},
            json={"display_name": "Different Name"},
        )
        assert conflict_key_res.status_code == 409
        assert conflict_key_res.json()["error"]["code"] == "idempotency_conflict"

        # 5. Stale version (If-Match: "1" while version is now 2)
        stale_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Suresh"},
        )
        assert stale_res.status_code == 409
        assert stale_res.json()["error"]["code"] == "version_conflict"
        assert stale_res.json()["error"]["details"]["current_version"] == 2

        # 6. Clear display name with whitespace-only -> None
        clear_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "   "},
        )
        assert clear_res.status_code == 200
        assert clear_res.json()["display_name"] is None
        assert clear_res.json()["version"] == 3

        # 7. Name exceeding 80 characters -> 422 validation_error
        too_long_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"3"', "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "A" * 81},
        )
        assert too_long_res.status_code == 422
        assert too_long_res.json()["error"]["code"] == "validation_error"

        # 8. Cross-store isolation: other store cannot rename or see bill
        cross_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**other_headers, "If-Match": '"3"', "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Hacked"},
        )
        assert cross_res.status_code == 404
        assert cross_res.json()["error"]["code"] == "not_found"

        # 9. Cancel bill then verify rename fails with bill_not_draft
        cancel_res = await client.post(
            f"/api/v1/bills/{bill_id}/cancel",
            headers={**headers, "If-Match": '"3"', "Idempotency-Key": str(uuid.uuid4())},
        )
        assert cancel_res.status_code == 200
        assert cancel_res.json()["status"] == "cancelled"

        cannot_rename_res = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={**headers, "If-Match": '"4"', "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "After Cancel"},
        )
        assert cannot_rename_res.status_code == 409
        assert cannot_rename_res.json()["error"]["code"] == "bill_not_draft"


@pytest.mark.asyncio
async def test_billing_list_recency_sorting_and_pagination() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="workspace-pagination-owner",
            phone="+919811223303",
            store_name="Pagination Store",
        )

        # Create 3 draft bills
        b1_res = await client.post(
            "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
        )
        b2_res = await client.post(
            "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
        )
        b3_res = await client.post(
            "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
        )
        b1_id = b1_res.json()["id"]
        b2_id = b2_res.json()["id"]
        b3_id = b3_res.json()["id"]

        # Rename bill 1 so its updated_at is most recent
        await client.patch(
            f"/api/v1/bills/{b1_id}",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Most Recent Bill 1"},
        )

        # Fetch with updated_at_desc sort, limit=2
        page1 = await client.get(
            "/api/v1/bills?status=draft&sort=updated_at_desc&limit=2",
            headers=headers,
        )
        assert page1.status_code == 200
        p1_data = page1.json()
        assert len(p1_data["items"]) == 2
        assert p1_data["items"][0]["id"] == b1_id
        cursor1 = p1_data["next_cursor"]
        assert cursor1 is not None

        # Fetch page 2
        page2 = await client.get(
            f"/api/v1/bills?status=draft&sort=updated_at_desc&limit=2&cursor={cursor1}",
            headers=headers,
        )
        assert page2.status_code == 200
        p2_data = page2.json()
        assert len(p2_data["items"]) == 1
        p1_ids = {item["id"] for item in p1_data["items"]}
        p2_ids = {item["id"] for item in p2_data["items"]}
        assert p1_ids.isdisjoint(p2_ids)
        assert p1_ids | p2_ids == {b1_id, b2_id, b3_id}
        assert p2_data["next_cursor"] is None


@pytest.mark.asyncio
async def test_billing_pagination_equal_timestamp_strict_keyset() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="workspace-equal-ts-owner",
            phone="+919811223304",
            store_name="Equal TS Store",
        )

        b1_res = await client.post(
            "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
        )
        b2_res = await client.post(
            "/api/v1/bills", headers={**headers, "Idempotency-Key": str(uuid.uuid4())}
        )
        b1_id = uuid.UUID(b1_res.json()["id"])
        b2_id = uuid.UUID(b2_res.json()["id"])

        # Force identical updated_at timestamps in database
        frozen_time = datetime(2026, 10, 10, 12, 0, 0, tzinfo=UTC)
        async with async_session_factory() as session:
            await session.execute(
                update(Bill).where(Bill.id.in_([b1_id, b2_id])).values(updated_at=frozen_time)
            )
            await session.commit()

        # Page with limit=1 using updated_at_desc
        p1 = await client.get(
            "/api/v1/bills?status=draft&sort=updated_at_desc&limit=1",
            headers=headers,
        )
        assert p1.status_code == 200
        p1_items = p1.json()["items"]
        assert len(p1_items) == 1
        cursor = p1.json()["next_cursor"]
        assert cursor is not None

        p2 = await client.get(
            f"/api/v1/bills?status=draft&sort=updated_at_desc&limit=1&cursor={cursor}",
            headers=headers,
        )
        assert p2.status_code == 200
        p2_items = p2.json()["items"]
        assert len(p2_items) == 1
        assert p1_items[0]["id"] != p2_items[0]["id"]
        assert {p1_items[0]["id"], p2_items[0]["id"]} == {str(b1_id), str(b2_id)}


@pytest.mark.asyncio
async def test_billing_pagination_cursor_validation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="workspace-cursor-val-owner",
            phone="+919811223305",
            store_name="Cursor Val Store",
        )

        # 1. Invalid string cursor for number_desc sort
        res1 = await client.get(
            "/api/v1/bills?sort=number_desc&cursor=invalid_not_a_number",
            headers=headers,
        )
        assert res1.status_code == 422
        assert res1.json()["error"]["code"] == "invalid_cursor"

        # 2. Base64 cursor intended for updated_at_desc sent to number_desc
        valid_updated_cursor = (
            base64.urlsafe_b64encode(
                json.dumps(
                    {
                        "sort": "updated_at_desc",
                        "updated_at": "2026-10-10T08:30:00.000000+00:00",
                        "id": str(uuid.uuid4()),
                    }
                ).encode()
            )
            .decode()
            .rstrip("=")
        )
        res2 = await client.get(
            f"/api/v1/bills?sort=number_desc&cursor={valid_updated_cursor}",
            headers=headers,
        )
        assert res2.status_code == 422
        assert res2.json()["error"]["code"] == "invalid_cursor"

        # 3. Numeric cursor sent to updated_at_desc sort
        res3 = await client.get(
            "/api/v1/bills?sort=updated_at_desc&cursor=42",
            headers=headers,
        )
        assert res3.status_code == 422
        assert res3.json()["error"]["code"] == "invalid_cursor"

        # 4. Corrupted base64 for updated_at_desc
        res4 = await client.get(
            "/api/v1/bills?sort=updated_at_desc&cursor=%%%not_valid_b64%%%",
            headers=headers,
        )
        assert res4.status_code == 422
        assert res4.json()["error"]["code"] == "invalid_cursor"

        # 5. Incompatible JSON payload inside base64 cursor
        wrong_json_cursor = (
            base64.urlsafe_b64encode(
                json.dumps({"sort": "wrong_sort", "updated_at": "bad"}).encode()
            )
            .decode()
            .rstrip("=")
        )
        res5 = await client.get(
            f"/api/v1/bills?sort=updated_at_desc&cursor={wrong_json_cursor}",
            headers=headers,
        )
        assert res5.status_code == 422
        assert res5.json()["error"]["code"] == "invalid_cursor"


# ---------------------------------------------------------------------------
# Composable bill-history filters
# ---------------------------------------------------------------------------


async def _owner_user_id(client: AsyncClient, headers: dict[str, str]) -> uuid.UUID:
    res = await client.get("/api/v1/auth/me", headers=headers)
    assert res.status_code == 200, res.text
    return uuid.UUID(res.json()["user"]["id"])


async def _seed_history(
    *,
    store_id: uuid.UUID,
    creator_user_id: uuid.UUID,
    entries: list[dict[str, Any]],
) -> dict[str, uuid.UUID]:
    """Insert customers and completed/draft bills with optional settlements."""
    number = 1
    customer_ids: dict[str, uuid.UUID] = {}
    async with async_session_factory() as session:
        for entry in entries:
            customer_id: uuid.UUID | None = None
            if entry.get("display_name") is not None:
                customer = Customer(
                    store_id=store_id,
                    phone_number=entry["phone_number"],
                    display_name=entry["display_name"],
                )
                session.add(customer)
                await session.flush()
                customer_id = customer.id
                if entry.get("key") is not None:
                    customer_ids[entry["key"]] = customer.id
            for spec in entry.get("bills", []):
                created_at = spec.get("bill_created_at")
                bill = Bill(
                    id=uuid.uuid4(),
                    store_id=store_id,
                    number=spec["number"],
                    status=spec.get("bill_status", "completed"),
                    total_paise=spec.get("amount_due_paise", 0),
                    creator_user_id=creator_user_id,
                    version=2,
                )
                if created_at is not None:
                    bill.created_at = created_at
                    bill.updated_at = created_at
                    bill.completed_at = created_at
                session.add(bill)
                await session.flush()
                number = max(number, bill.number) + 1

                method = spec.get("method")
                if method is None:
                    continue
                status = spec.get("status", "outstanding" if method == "credit" else "paid")
                amount_due = spec.get("amount_due_paise", 0)
                if method == "credit":
                    tendered, change, upi_conf, upi_ref = 0, 0, None, None
                elif method == "cash":
                    tendered, change, upi_conf, upi_ref = amount_due, 0, None, None
                else:  # upi
                    tendered, change, upi_conf, upi_ref = amount_due, 0, "manual", "UPI-REF"
                session.add(
                    BillSettlement(
                        id=uuid.uuid4(),
                        store_id=store_id,
                        bill_id=bill.id,
                        method=method,
                        status=status,
                        amount_due_paise=amount_due,
                        amount_tendered_paise=tendered,
                        change_due_paise=change,
                        customer_id=customer_id,
                        upi_confirmation=upi_conf,
                        upi_reference=upi_ref,
                        credit_due_date=spec.get("credit_due_date"),
                        note=None,
                        recorded_by_user_id=creator_user_id,
                    )
                )
                await session.flush()
        await session.commit()
    return customer_ids


async def _numbers(client: AsyncClient, headers: dict[str, str], query: str) -> list[int]:
    res = await client.get(f"/api/v1/bills?{query}", headers=headers)
    assert res.status_code == 200, res.text
    return [item["number"] for item in res.json()["items"]]


@pytest.mark.asyncio
async def test_bills_filter_by_method_and_settlement_status() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-1",
            phone="+919711000001",
            store_name="Bill Filter Store 1",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        await _seed_history(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "key": "A",
                    "phone_number": "+919000001001",
                    "display_name": "Customer A",
                    "bills": [
                        {"number": 1, "method": "cash", "amount_due_paise": 500},
                        {"number": 3, "method": "upi", "amount_due_paise": 700},
                    ],
                },
                {
                    "key": "B",
                    "phone_number": "+919000001002",
                    "display_name": "Customer B",
                    "bills": [{"number": 2, "method": "credit", "amount_due_paise": 900}],
                },
            ],
        )

        assert await _numbers(client, headers, "method=cash") == [1]
        assert await _numbers(client, headers, "method=credit") == [2]
        assert await _numbers(client, headers, "method=upi") == [3]
        assert await _numbers(client, headers, "settlement_status=outstanding") == [2]
        assert await _numbers(client, headers, "settlement_status=paid") == [3, 1]
        assert await _numbers(client, headers, "method=credit&settlement_status=outstanding") == [2]
        assert await _numbers(client, headers, "method=cash&settlement_status=outstanding") == []


@pytest.mark.asyncio
async def test_bills_customer_id_filter_and_cross_store_isolation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store1_str, headers1 = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-2a",
            phone="+919711000002",
            store_name="Bill Filter Store 2A",
        )
        _, store2_str, headers2 = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-2b",
            phone="+919711000003",
            store_name="Bill Filter Store 2B",
        )
        store1_id = uuid.UUID(store1_str)
        store2_id = uuid.UUID(store2_str)
        owner1 = await _owner_user_id(client, headers1)
        owner2 = await _owner_user_id(client, headers2)

        ids1 = await _seed_history(
            store_id=store1_id,
            creator_user_id=owner1,
            entries=[
                {
                    "key": "A",
                    "phone_number": "+919000002001",
                    "display_name": "Store1 A",
                    "bills": [
                        {"number": 1, "method": "credit", "amount_due_paise": 100},
                        {"number": 2, "method": "cash", "amount_due_paise": 200},
                    ],
                },
                {
                    "key": "B",
                    "phone_number": "+919000002002",
                    "display_name": "Store1 B",
                    "bills": [{"number": 3, "method": "credit", "amount_due_paise": 300}],
                },
            ],
        )
        ids2 = await _seed_history(
            store_id=store2_id,
            creator_user_id=owner2,
            entries=[
                {
                    "key": "X",
                    "phone_number": "+919000002003",
                    "display_name": "Store2 X",
                    "bills": [{"number": 1, "method": "credit", "amount_due_paise": 400}],
                }
            ],
        )

        assert await _numbers(client, headers1, f"customer_id={ids1['A']}") == [2, 1]
        assert await _numbers(client, headers1, f"customer_id={ids1['B']}") == [3]
        # Store 1 must not see store 2's customer bills.
        assert await _numbers(client, headers1, f"customer_id={ids2['X']}") == []
        # Store 2 must not see store 1's customer bills.
        assert await _numbers(client, headers2, f"customer_id={ids1['A']}") == []
        assert await _numbers(client, headers2, f"customer_id={ids2['X']}") == [1]


@pytest.mark.asyncio
async def test_bills_search_exact_number_customer_and_wildcard_escaping() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-3",
            phone="+919711000004",
            store_name="Bill Search Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        await _seed_history(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "key": "R",
                    "phone_number": "+919876543210",
                    "display_name": "Ramesh Kumar",
                    "bills": [{"number": 42, "method": "credit", "amount_due_paise": 100}],
                },
                {
                    "key": "P",
                    "phone_number": "+919000003001",
                    "display_name": "50% Off",
                    "bills": [{"number": 7, "method": "cash", "amount_due_paise": 100}],
                },
            ],
        )
        # A draft bill with no settlement is only reachable by exact number.
        async with async_session_factory() as session:
            session.add(
                Bill(
                    id=uuid.uuid4(),
                    store_id=store_id,
                    number=50,
                    status="draft",
                    total_paise=0,
                    creator_user_id=owner_id,
                    version=1,
                )
            )
            await session.commit()

        assert await _numbers(client, headers, "q=42") == [42]
        assert await _numbers(client, headers, "q=50") == [50]
        assert await _numbers(client, headers, "q=Ramesh") == [42]
        assert await _numbers(client, headers, "q=9876") == [42]
        # '%' matches only the literal percent in a name, never every bill.
        assert await _numbers(client, headers, "q=%25") == [7]
        # An empty query is ignored and returns everything newest-first.
        assert await _numbers(client, headers, "q=") == [50, 42, 7]
        assert await _numbers(client, headers, "q=zzz") == []


@pytest.mark.asyncio
async def test_bills_date_range_is_inclusive_kolkata_calendar_dates() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-4",
            phone="+919711000005",
            store_name="Bill Date Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        await _seed_history(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "key": "A",
                    "phone_number": "+919000004001",
                    "display_name": "Date Customer",
                    "bills": [
                        # 2026-05-10 20:00 IST -> 2026-05-10 14:30 UTC (May 10 IST)
                        {
                            "number": 1,
                            "method": "cash",
                            "amount_due_paise": 100,
                            "bill_created_at": datetime(2026, 5, 10, 14, 30, tzinfo=UTC),
                        },
                        # 2026-05-11 02:00 IST -> 2026-05-10 20:30 UTC (May 11 IST)
                        {
                            "number": 2,
                            "method": "cash",
                            "amount_due_paise": 100,
                            "bill_created_at": datetime(2026, 5, 10, 20, 30, tzinfo=UTC),
                        },
                        # 2026-05-11 10:30 IST -> 2026-05-11 05:00 UTC (May 11 IST)
                        {
                            "number": 3,
                            "method": "cash",
                            "amount_due_paise": 100,
                            "bill_created_at": datetime(2026, 5, 11, 5, 0, tzinfo=UTC),
                        },
                    ],
                }
            ],
        )

        assert await _numbers(client, headers, "date_from=2026-05-10&date_to=2026-05-10") == [1]
        assert await _numbers(client, headers, "date_from=2026-05-11&date_to=2026-05-11") == [3, 2]
        assert await _numbers(client, headers, "date_to=2026-05-10") == [1]
        assert await _numbers(client, headers, "date_from=2026-05-11") == [3, 2]
        # No bills exist before this window.
        assert await _numbers(client, headers, "date_to=2026-05-09") == []


@pytest.mark.asyncio
async def test_bills_invalid_date_range_returns_validation_error() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-5",
            phone="+919711000006",
            store_name="Bill Invalid Range Store",
        )
        res = await client.get(
            "/api/v1/bills?date_from=2026-05-11&date_to=2026-05-10",
            headers=headers,
        )
        assert res.status_code == 422
        error = res.json()["error"]
        assert error["code"] == "validation_error"
        assert "date_from" in error["details"]
        assert "date_to" in error["details"]


@pytest.mark.asyncio
async def test_bills_composed_filters_and_pagination() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="bill-filter-owner-6",
            phone="+919711000007",
            store_name="Bill Composed Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        ids = await _seed_history(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "key": "A",
                    "phone_number": "+919000006001",
                    "display_name": "Compose A",
                    "bills": [
                        {"number": 1, "method": "cash", "amount_due_paise": 100},
                        {"number": 2, "method": "credit", "amount_due_paise": 200},
                        {"number": 3, "method": "cash", "amount_due_paise": 300},
                    ],
                },
                {
                    "key": "B",
                    "phone_number": "+919000006002",
                    "display_name": "Compose B",
                    "bills": [{"number": 4, "method": "credit", "amount_due_paise": 400}],
                },
            ],
        )

        assert await _numbers(
            client,
            headers,
            f"customer_id={ids['A']}&settlement_status=outstanding",
        ) == [2]
        assert await _numbers(client, headers, f"customer_id={ids['A']}&method=cash") == [3, 1]
        assert await _numbers(
            client,
            headers,
            f"method=credit&settlement_status=outstanding&customer_id={ids['B']}",
        ) == [4]

        # Pagination under a filter returns every matching bill exactly once.
        seen: list[int] = []
        cursor: str | None = None
        for _ in range(5):
            query = f"method=cash&customer_id={ids['A']}&limit=1"
            if cursor:
                query += f"&cursor={cursor}"
            res = await client.get(f"/api/v1/bills?{query}", headers=headers)
            assert res.status_code == 200, res.text
            data = res.json()
            seen.extend(item["number"] for item in data["items"])
            cursor = data["next_cursor"]
            if cursor is None:
                break
        assert seen == [3, 1]
        assert cursor is None

        # The existing detail endpoint still returns settlement + customer.
        listing = await client.get("/api/v1/bills?q=4", headers=headers)
        bill_id = listing.json()["items"][0]["id"]
        detail_ok = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert detail_ok.status_code == 200
        assert detail_ok.json()["settlement"]["method"] == "credit"
        assert detail_ok.json()["customer"]["display_name"] == "Compose B"
