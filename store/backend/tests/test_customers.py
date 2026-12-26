import base64
import json
import uuid
from datetime import UTC, date, datetime, timedelta
from typing import Any
from unittest.mock import AsyncMock
from zoneinfo import ZoneInfo

import pytest
from httpx import ASGITransport, AsyncClient

from src.billing.models import Bill, BillSettlement
from src.customers.models import Customer
from src.customers.service import CustomerService
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_customer_lookup_and_tenant_isolation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers1 = await bootstrap_test_store(
            client=client,
            uid="cust-owner-1",
            phone="+919811223311",
            store_name="Cust Store 1",
        )
        _, _, headers2 = await bootstrap_test_store(
            client=client,
            uid="cust-owner-2",
            phone="+919811223312",
            store_name="Cust Store 2",
        )

        # 1. Lookup non-existent customer -> 404 customer_not_found
        res_not_found = await client.get(
            "/api/v1/customers/lookup?phone_number=%2B919876543210",
            headers=headers1,
        )
        assert res_not_found.status_code == 404
        assert res_not_found.json()["error"]["code"] == "customer_not_found"

        # 2. Lookup with unnormalized 10-digit phone number (non-existent)
        res_unnorm = await client.get(
            "/api/v1/customers/lookup?phone_number=9876543210",
            headers=headers1,
        )
        assert res_unnorm.status_code == 404
        assert res_unnorm.json()["error"]["code"] == "customer_not_found"

        # 3. Create customer directly in DB for Store 1
        store1_id = uuid.UUID(headers1["X-Store-ID"])
        async with async_session_factory() as session:
            cust = Customer(
                store_id=store1_id,
                phone_number="+919876543210",
                display_name="Ramesh Kumar",
            )
            session.add(cust)
            await session.commit()

        # 4. Lookup from Store 1 with explicit E.164
        res_found = await client.get(
            "/api/v1/customers/lookup?phone_number=%2B919876543210",
            headers=headers1,
        )
        assert res_found.status_code == 200
        data = res_found.json()
        assert data["phone_number"] == "+919876543210"
        assert data["display_name"] == "Ramesh Kumar"

        # 5. Lookup from Store 1 with 10-digit number (normalized automatically)
        res_norm = await client.get(
            "/api/v1/customers/lookup?phone_number=9876543210",
            headers=headers1,
        )
        assert res_norm.status_code == 200
        assert res_norm.json()["phone_number"] == "+919876543210"

        # 6. Cross-store isolation: Store 2 cannot see Store 1's customer
        res_cross = await client.get(
            "/api/v1/customers/lookup?phone_number=%2B919876543210",
            headers=headers2,
        )
        assert res_cross.status_code == 404
        assert res_cross.json()["error"]["code"] == "customer_not_found"


@pytest.mark.asyncio
async def test_customer_upsert_for_checkout_behavior_and_no_commit() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, h1 = await bootstrap_test_store(
            client=client,
            uid="cust-upsert-1",
            phone="+919811223313",
            store_name="Cust Upsert Store 1",
        )
        _, _, h2 = await bootstrap_test_store(
            client=client,
            uid="cust-upsert-2",
            phone="+919811223314",
            store_name="Cust Upsert Store 2",
        )
        store1_id = uuid.UUID(h1["X-Store-ID"])
        store2_id = uuid.UUID(h2["X-Store-ID"])
        phone = "9876543210"

        async with async_session_factory() as session:
            # 1. Upsert for checkout creates customer and DOES NOT commit
            commit_mock = AsyncMock()
            orig_commit = session.commit
            session.commit = commit_mock  # type: ignore[method-assign]

        cust1 = await CustomerService.upsert_for_checkout(
            session,
            store_id=store1_id,
            phone_number=phone,
            display_name="  Ramesh Kumar  ",
        )
        assert cust1.phone_number == "+919876543210"
        assert cust1.display_name == "Ramesh Kumar"
        assert commit_mock.await_count == 0

        # Restore commit and manually commit for test continuation
        session.commit = orig_commit  # type: ignore[method-assign]
        await session.commit()

        # 2. Same store, changed name -> updates name without commit
        session.commit = commit_mock  # type: ignore[method-assign]
        cust1_updated = await CustomerService.upsert_for_checkout(
            session,
            store_id=store1_id,
            phone_number=phone,
            display_name="Ramesh K.",
        )
        assert cust1_updated.id == cust1.id
        assert cust1_updated.display_name == "Ramesh K."
        assert commit_mock.await_count == 0
        session.commit = orig_commit  # type: ignore[method-assign]
        await session.commit()

        # 3. Same phone in Store 2 creates an independent customer
        cust2 = await CustomerService.upsert_for_checkout(
            session,
            store_id=store2_id,
            phone_number=phone,
            display_name="Different Store Customer",
        )
        assert cust2.id != cust1.id
        assert cust2.store_id == store2_id
        assert cust2.phone_number == "+919876543210"
        await session.commit()


# ---------------------------------------------------------------------------
# Customers directory reads (GET /api/v1/customers and /{customer_id})
# ---------------------------------------------------------------------------


async def _owner_user_id(client: AsyncClient, headers: dict[str, str]) -> uuid.UUID:
    res = await client.get("/api/v1/auth/me", headers=headers)
    assert res.status_code == 200, res.text
    return uuid.UUID(res.json()["user"]["id"])


def _kolkata_today() -> date:
    return datetime.now(ZoneInfo("Asia/Kolkata")).date()


async def _seed_credit_data(
    *,
    store_id: uuid.UUID,
    creator_user_id: uuid.UUID,
    entries: list[dict[str, Any]],
) -> None:
    """Insert customers with completed bills/settlements directly for determinism."""
    number = 1
    async with async_session_factory() as session:
        for entry in entries:
            customer = Customer(
                store_id=store_id,
                phone_number=entry["phone_number"],
                display_name=entry["display_name"],
            )
            if entry.get("created_at") is not None:
                customer.created_at = entry["created_at"]
                customer.updated_at = entry["created_at"]
            session.add(customer)
            await session.flush()
            for spec in entry.get("bills", []):
                created_at = spec.get("bill_created_at")
                bill = Bill(
                    id=uuid.uuid4(),
                    store_id=store_id,
                    number=spec.get("number", number),
                    status="completed",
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

                method = spec.get("method", "credit")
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
                        customer_id=customer.id,
                        upi_confirmation=upi_conf,
                        upi_reference=upi_ref,
                        credit_due_date=spec.get("credit_due_date"),
                        note=None,
                        recorded_by_user_id=creator_user_id,
                    )
                )
                await session.flush()
        await session.commit()


@pytest.mark.asyncio
async def test_customers_list_default_order_and_credit_aggregates() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-1",
            phone="+919700000001",
            store_name="Directory Store 1",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)
        today = _kolkata_today()

        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "phone_number": "+919000000001",
                    "display_name": "Alice",
                    "bills": [
                        {
                            "number": 1,
                            "amount_due_paise": 5000,
                            "credit_due_date": today - timedelta(days=1),
                            "bill_created_at": datetime(2026, 5, 1, tzinfo=UTC),
                        },
                        {
                            "number": 2,
                            "amount_due_paise": 3000,
                            "credit_due_date": None,
                            "bill_created_at": datetime(2026, 5, 2, tzinfo=UTC),
                        },
                    ],
                },
                {
                    "phone_number": "+919000000002",
                    "display_name": "Bob",
                    "bills": [
                        {
                            "number": 3,
                            "amount_due_paise": 10000,
                            "credit_due_date": today + timedelta(days=3),
                            "bill_created_at": datetime(2026, 5, 3, tzinfo=UTC),
                        }
                    ],
                },
                {
                    "phone_number": "+919000000003",
                    "display_name": "Carol",
                    "bills": [
                        {
                            "number": 4,
                            "amount_due_paise": 2000,
                            "method": "cash",
                            "bill_created_at": datetime(2026, 5, 4, tzinfo=UTC),
                        }
                    ],
                },
            ],
        )

        res = await client.get("/api/v1/customers", headers=headers)
        assert res.status_code == 200, res.text
        items = res.json()["items"]
        assert [item["display_name"] for item in items] == ["Bob", "Alice", "Carol"]
        assert res.json()["next_cursor"] is None

        by_name = {item["display_name"]: item for item in items}
        assert by_name["Bob"]["outstanding_credit_paise"] == 10000
        assert by_name["Bob"]["outstanding_bill_count"] == 1
        assert by_name["Bob"]["overdue_credit_paise"] == 0
        assert by_name["Bob"]["overdue_bill_count"] == 0
        assert by_name["Alice"]["outstanding_credit_paise"] == 8000
        assert by_name["Alice"]["outstanding_bill_count"] == 2
        assert by_name["Alice"]["overdue_credit_paise"] == 5000
        assert by_name["Alice"]["overdue_bill_count"] == 1
        assert by_name["Carol"]["outstanding_credit_paise"] == 0
        assert by_name["Carol"]["outstanding_bill_count"] == 0
        # last_purchase_at comes from bill created_at, including non-credit bills.
        assert by_name["Carol"]["last_purchase_at"].startswith("2026-05-04")
        assert by_name["Alice"]["last_purchase_at"].startswith("2026-05-02")


@pytest.mark.asyncio
async def test_customers_search_name_phone_and_wildcard_escaping() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-search",
            phone="+919700000002",
            store_name="Directory Search Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {"phone_number": "+919876543210", "display_name": "Ramesh Kumar"},
                {"phone_number": "+919000000050", "display_name": "50% Off Store"},
                {"phone_number": "+919000000060", "display_name": "Under_score"},
            ],
        )

        async def names_for(q: str) -> list[str]:
            res = await client.get("/api/v1/customers", headers=headers, params={"q": q})
            assert res.status_code == 200, res.text
            return [item["display_name"] for item in res.json()["items"]]

        assert await names_for("Ramesh") == ["Ramesh Kumar"]
        assert await names_for("9876") == ["Ramesh Kumar"]
        # '%' and '_' are literal, never SQL wildcards.
        assert await names_for("%") == ["50% Off Store"]
        assert await names_for("_") == ["Under_score"]
        assert await names_for("50% Off") == ["50% Off Store"]


@pytest.mark.asyncio
async def test_customers_credit_state_filters_and_null_due() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-filters",
            phone="+919700000003",
            store_name="Directory Filter Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)
        today = _kolkata_today()

        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "phone_number": "+919000000101",
                    "display_name": "Overdue",
                    "bills": [
                        {
                            "number": 1,
                            "amount_due_paise": 4000,
                            "credit_due_date": today - timedelta(days=5),
                        }
                    ],
                },
                {
                    "phone_number": "+919000000102",
                    "display_name": "Future",
                    "bills": [
                        {
                            "number": 2,
                            "amount_due_paise": 7000,
                            "credit_due_date": today + timedelta(days=5),
                        }
                    ],
                },
                {
                    "phone_number": "+919000000103",
                    "display_name": "NullDue",
                    "bills": [{"number": 3, "amount_due_paise": 1000, "credit_due_date": None}],
                },
                {"phone_number": "+919000000104", "display_name": "NoCredit"},
            ],
        )

        async def names(credit_state: str) -> set[str]:
            res = await client.get(
                "/api/v1/customers", headers=headers, params={"credit_state": credit_state}
            )
            assert res.status_code == 200, res.text
            return {item["display_name"] for item in res.json()["items"]}

        assert await names("all") == {"Overdue", "Future", "NullDue", "NoCredit"}
        assert await names("has_credit") == {"Overdue", "Future", "NullDue"}
        assert await names("overdue") == {"Overdue"}
        # Null due dates are outstanding but not overdue.
        assert await names("has_credit") >= {"NullDue"}
        assert "NullDue" not in await names("overdue")


@pytest.mark.asyncio
async def test_customers_overdue_uses_kolkata_calendar_date() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-boundary",
            phone="+919700000004",
            store_name="Boundary Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)
        today = _kolkata_today()

        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "phone_number": "+919000000201",
                    "display_name": "DueToday",
                    "bills": [{"number": 1, "amount_due_paise": 1000, "credit_due_date": today}],
                },
                {
                    "phone_number": "+919000000202",
                    "display_name": "DueYesterday",
                    "bills": [
                        {
                            "number": 2,
                            "amount_due_paise": 2000,
                            "credit_due_date": today - timedelta(days=1),
                        }
                    ],
                },
            ],
        )

        res = await client.get("/api/v1/customers", headers=headers)
        by_name = {item["display_name"]: item for item in res.json()["items"]}
        assert by_name["DueToday"]["overdue_credit_paise"] == 0
        assert by_name["DueToday"]["overdue_bill_count"] == 0
        assert by_name["DueYesterday"]["overdue_credit_paise"] == 2000
        assert by_name["DueYesterday"]["overdue_bill_count"] == 1


@pytest.mark.asyncio
async def test_customers_sort_modes() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-sorts",
            phone="+919700000005",
            store_name="Sorts Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "phone_number": "+919000000301",
                    "display_name": "Zeta",
                    "created_at": datetime(2026, 1, 1, tzinfo=UTC),
                    "bills": [
                        {
                            "number": 1,
                            "amount_due_paise": 100,
                            "bill_created_at": datetime(2026, 1, 1, tzinfo=UTC),
                        }
                    ],
                },
                {
                    "phone_number": "+919000000302",
                    "display_name": "Mid",
                    "created_at": datetime(2026, 2, 1, tzinfo=UTC),
                    "bills": [
                        {
                            "number": 2,
                            "amount_due_paise": 300,
                            "bill_created_at": datetime(2026, 3, 1, tzinfo=UTC),
                        }
                    ],
                },
                {
                    "phone_number": "+919000000303",
                    "display_name": "Alpha",
                    "created_at": datetime(2026, 3, 1, tzinfo=UTC),
                },
            ],
        )

        async def names(sort: str) -> list[str]:
            res = await client.get("/api/v1/customers", headers=headers, params={"sort": sort})
            assert res.status_code == 200, res.text
            return [item["display_name"] for item in res.json()["items"]]

        assert await names("outstanding_desc") == ["Mid", "Zeta", "Alpha"]
        assert await names("recent_purchase_desc") == ["Mid", "Zeta", "Alpha"]
        assert await names("created_at_desc") == ["Alpha", "Mid", "Zeta"]
        assert await names("name_asc") == ["Alpha", "Mid", "Zeta"]


@pytest.mark.asyncio
async def test_customers_stable_pagination_on_tied_outstanding() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-pagination",
            phone="+919700000006",
            store_name="Pagination Customers Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)

        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {
                    "phone_number": f"+9190000004{i:02d}",
                    "display_name": f"Tied {i}",
                    "bills": [{"number": i, "amount_due_paise": 1000}],
                }
                for i in range(1, 4)
            ],
        )

        seen: list[str] = []
        cursor: str | None = None
        for _ in range(5):
            params: dict[str, str] = {"limit": "1"}
            if cursor:
                params["cursor"] = cursor
            res = await client.get("/api/v1/customers", headers=headers, params=params)
            assert res.status_code == 200, res.text
            data = res.json()
            seen.extend(item["id"] for item in data["items"])
            cursor = data["next_cursor"]
            if cursor is None:
                break

        assert len(seen) == 3
        assert len(set(seen)) == 3
        assert cursor is None


@pytest.mark.asyncio
async def test_customers_cross_store_isolation_and_missing_id() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store1_str, headers1 = await bootstrap_test_store(
            client=client,
            uid="dir-owner-iso-1",
            phone="+919700000007",
            store_name="Isolation Store 1",
        )
        _, store2_str, headers2 = await bootstrap_test_store(
            client=client,
            uid="dir-owner-iso-2",
            phone="+919700000008",
            store_name="Isolation Store 2",
        )
        store1_id = uuid.UUID(store1_str)
        store2_id = uuid.UUID(store2_str)

        async with async_session_factory() as session:
            c1 = Customer(store_id=store1_id, phone_number="+919000000501", display_name="S1")
            c2 = Customer(store_id=store2_id, phone_number="+919000000502", display_name="S2")
            session.add_all([c1, c2])
            await session.commit()
            c1_id = c1.id

        # Store 2 cannot see store 1's customer detail; same 404 as a missing id.
        cross = await client.get(f"/api/v1/customers/{c1_id}", headers=headers2)
        assert cross.status_code == 404
        assert cross.json()["error"]["code"] == "customer_not_found"

        missing = await client.get(f"/api/v1/customers/{uuid.uuid4()}", headers=headers1)
        assert missing.status_code == 404
        assert missing.json()["error"]["code"] == "customer_not_found"

        list1 = await client.get("/api/v1/customers", headers=headers1)
        list2 = await client.get("/api/v1/customers", headers=headers2)
        names1 = {item["display_name"] for item in list1.json()["items"]}
        names2 = {item["display_name"] for item in list2.json()["items"]}
        assert names1 == {"S1"}
        assert names2 == {"S2"}

        ok = await client.get(f"/api/v1/customers/{c1_id}", headers=headers1)
        assert ok.status_code == 200
        assert ok.json()["display_name"] == "S1"
        assert ok.json()["outstanding_credit_paise"] == 0
        assert ok.json()["last_purchase_at"] is None


@pytest.mark.asyncio
async def test_customers_list_cursor_and_limit_validation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="dir-owner-validation",
            phone="+919700000009",
            store_name="Customer Validation Store",
        )
        store_id = uuid.UUID(store_id_str)
        owner_id = await _owner_user_id(client, headers)
        await _seed_credit_data(
            store_id=store_id,
            creator_user_id=owner_id,
            entries=[
                {"phone_number": "+919000000601", "display_name": "V1"},
                {"phone_number": "+919000000602", "display_name": "V2"},
            ],
        )

        bad = await client.get("/api/v1/customers?cursor=not-a-cursor", headers=headers)
        assert bad.status_code == 422
        assert bad.json()["error"]["code"] == "invalid_cursor"

        # A decodable cursor whose value does not parse for the chosen sort is rejected.
        bad_value_cursor = (
            base64.urlsafe_b64encode(
                json.dumps(
                    {"sort": "outstanding_desc", "value": "not-an-int", "id": str(uuid.uuid4())}
                ).encode()
            )
            .decode()
            .rstrip("=")
        )
        bad_value = await client.get(
            f"/api/v1/customers?cursor={bad_value_cursor}", headers=headers
        )
        assert bad_value.status_code == 422
        assert bad_value.json()["error"]["code"] == "invalid_cursor"

        # A cursor for a different sort is rejected for the default sort.
        wrong_sort_cursor = (
            base64.urlsafe_b64encode(
                json.dumps({"sort": "name_asc", "value": "V1", "id": str(uuid.uuid4())}).encode()
            )
            .decode()
            .rstrip("=")
        )
        wrong_sort = await client.get(
            f"/api/v1/customers?cursor={wrong_sort_cursor}", headers=headers
        )
        assert wrong_sort.status_code == 422
        assert wrong_sort.json()["error"]["code"] == "invalid_cursor"

        # A limit below 1 is clamped to 1.
        clamped = await client.get("/api/v1/customers?limit=0", headers=headers)
        assert clamped.status_code == 200
        assert len(clamped.json()["items"]) == 1

        # A limit above 100 is accepted (clamped internally).
        high = await client.get("/api/v1/customers?limit=1000", headers=headers)
        assert high.status_code == 200
