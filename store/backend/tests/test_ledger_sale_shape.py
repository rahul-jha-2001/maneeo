import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from pydantic import ValidationError
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from src.imports.schemas import SnapshotLedgerEntry
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store

_INSERT_FROM_OPENING = text(
    "INSERT INTO inventory_ledger_entries "
    "(id, store_id, product_id, delta_base_quantity, type, actor_user_id, created_at) "
    "SELECT gen_random_uuid(), store_id, product_id, :delta, :type, actor_user_id, now() "
    "FROM inventory_ledger_entries WHERE type = 'opening' LIMIT 1"
)


async def _store_with_opening_stock() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client, uid="ledger-shape-owner")
        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Ledger Shape Soap",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 2000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 5,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 2000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert res.status_code == 201, res.text


@pytest.mark.parametrize("delta", [-1, 1])
async def test_database_rejects_sale_ledger_row_without_a_bill(delta: int) -> None:
    await _store_with_opening_stock()
    async with async_session_factory() as session:
        with pytest.raises(IntegrityError, match="chk_inventory_ledger_sale_shape"):
            await session.execute(_INSERT_FROM_OPENING, {"delta": delta, "type": "sale"})


async def test_database_still_allows_billless_non_sale_ledger_rows() -> None:
    await _store_with_opening_stock()
    async with async_session_factory() as session:
        await session.execute(_INSERT_FROM_OPENING, {"delta": 1, "type": "correction"})
        await session.commit()


@pytest.mark.parametrize(
    ("delta", "bill_id"),
    [(1, uuid.uuid4()), (0, uuid.uuid4()), (-1, None)],
)
def test_import_schema_rejects_malformed_sale_entry(delta: int, bill_id: uuid.UUID | None) -> None:
    with pytest.raises(ValidationError, match="negative delta and a bill_id"):
        SnapshotLedgerEntry(
            id=uuid.uuid4(),
            product_id=uuid.uuid4(),
            delta_base_quantity=delta,
            type="sale",
            bill_id=bill_id,
        )


def test_import_schema_accepts_well_formed_sale_entry() -> None:
    entry = SnapshotLedgerEntry(
        id=uuid.uuid4(),
        product_id=uuid.uuid4(),
        delta_base_quantity=-2,
        type="sale",
        bill_id=uuid.uuid4(),
    )
    assert entry.type == "sale"
