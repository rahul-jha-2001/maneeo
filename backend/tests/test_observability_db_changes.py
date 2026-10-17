import uuid
from typing import Any

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from src.customers.models import Customer
from src.main import app
from src.shared.database import async_session_factory
from src.shared.observability import db_changes
from tests.conftest import bootstrap_test_store
from tests.test_observability_tracing import _draft_bill_with_one_line

Events = list[dict[str, Any]]


def _db_events(events: Events, kind: str) -> list[dict[str, Any]]:
    return [e for e in events if e["event"] == f"db.changes.{kind}"]


async def _store_id() -> uuid.UUID:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, _ = await bootstrap_test_store(client)
    return uuid.UUID(store_id)


async def test_insert_update_delete_are_recorded_with_old_and_new(log_events: Events) -> None:
    store_id = await _store_id()
    log_events.clear()

    async with async_session_factory() as session:
        customer = Customer(store_id=store_id, phone_number="+919876543210", display_name="Asha")
        session.add(customer)
        await session.commit()
        customer_id = customer.id

    inserted = _db_events(log_events, "committed")[0]["changes"][0]
    assert inserted["table"] == "customers"
    assert inserted["op"] == "insert"
    assert inserted["pk"] == str(customer_id)
    assert inserted["columns"]["display_name"] == [None, "Asha"]

    log_events.clear()
    async with async_session_factory() as session:
        loaded = await session.scalar(select(Customer).where(Customer.id == customer_id))
        assert loaded is not None
        loaded.display_name = "Asha K"
        await session.commit()

    updated = _db_events(log_events, "committed")[0]["changes"][0]
    assert updated["op"] == "update"
    assert updated["columns"] == {"display_name": ["Asha", "Asha K"]}

    log_events.clear()
    async with async_session_factory() as session:
        loaded = await session.scalar(select(Customer).where(Customer.id == customer_id))
        assert loaded is not None
        await session.delete(loaded)
        await session.commit()

    deleted = _db_events(log_events, "committed")[0]["changes"][0]
    assert deleted["op"] == "delete"
    assert deleted["pk"] == str(customer_id)
    assert deleted["columns"] == {}


async def test_rollback_emits_rolled_back_with_attempted_changes(log_events: Events) -> None:
    store_id = await _store_id()
    log_events.clear()

    async with async_session_factory() as session:
        session.add(Customer(store_id=store_id, phone_number="+919811111111", display_name="Ravi"))
        await session.flush()
        await session.rollback()

    assert _db_events(log_events, "committed") == []
    rolled_back = _db_events(log_events, "rolled_back")[0]
    assert rolled_back["changes"][0]["op"] == "insert"
    assert rolled_back["count"] == 1


async def test_nothing_emitted_when_no_changes(log_events: Events) -> None:
    await _store_id()
    log_events.clear()

    async with async_session_factory() as session:
        await session.scalar(select(Customer.id).limit(1))
        await session.commit()

    assert _db_events(log_events, "committed") == []
    assert _db_events(log_events, "rolled_back") == []


async def test_masked_and_omitted_columns_never_appear_with_raw_values(
    log_events: Events,
) -> None:
    store_id = await _store_id()
    log_events.clear()

    async with async_session_factory() as session:
        session.add(Customer(store_id=store_id, phone_number="+919822222222", display_name="Meera"))
        await session.commit()

    columns = _db_events(log_events, "committed")[0]["changes"][0]["columns"]
    assert columns["phone_number"] == "***"
    assert "+919822222222" not in repr(log_events)
    assert {"content", "thumbnail", "embedding"} <= db_changes.OMITTED_COLUMNS
    assert {"phone_number", "firebase_uid", "join_code", "upi_vpa"} <= db_changes.MASKED_COLUMNS


async def test_more_than_200_rows_truncates_and_flags(log_events: Events) -> None:
    store_id = await _store_id()
    log_events.clear()

    async with async_session_factory() as session:
        session.add_all(
            Customer(store_id=store_id, phone_number=f"+9190000{n:05d}", display_name=f"C{n}")
            for n in range(201)
        )
        await session.commit()

    event = _db_events(log_events, "committed")[0]
    assert event["truncated"] is True
    assert event["count"] == 201
    assert len(event["changes"]) == 200


async def test_listener_error_does_not_break_the_commit(
    log_events: Events, monkeypatch: pytest.MonkeyPatch
) -> None:
    store_id = await _store_id()

    def explode(session: Any) -> None:
        raise RuntimeError("recorder bug")

    monkeypatch.setattr(db_changes, "collect_changes", explode)
    log_events.clear()

    async with async_session_factory() as session:
        session.add(Customer(store_id=store_id, phone_number="+919833333333", display_name="Kiran"))
        await session.commit()

    async with async_session_factory() as session:
        assert await session.scalar(select(Customer.id).where(Customer.display_name == "Kiran"))
    errors = [e for e in log_events if e["event"] == "observability.db_changes.error"]
    assert errors
    assert errors[0]["level"] == "warning"


async def test_checkout_records_stock_and_bill_changes(log_events: Events) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        bill_id, version = await _draft_bill_with_one_line(client, headers)
        log_events.clear()
        res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 10000},
        )

    assert res.status_code == 200, res.text
    changes = _db_events(log_events, "committed")[-1]["changes"]
    by_table = {c["table"]: c for c in changes}
    assert by_table["products"]["columns"]["stock_base_quantity"] == [10, 9]
    assert by_table["bills"]["columns"]["status"] == ["draft", "completed"]
    assert by_table["inventory_ledger_entries"]["op"] == "insert"
    assert by_table["bill_settlements"]["op"] == "insert"
