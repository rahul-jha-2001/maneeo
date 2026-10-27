import uuid
from collections import defaultdict
from datetime import UTC, datetime, timedelta

from src.demo_store.scenario import (
    DEMO_FIXTURE_VERSION,
    build_demo_snapshot,
    demo_product_id,
)


def test_demo_snapshot_has_complete_priced_catalog_and_stock_states() -> None:
    seed_time = datetime(2026, 10, 27, 12, 0, tzinfo=UTC)
    snapshot = build_demo_snapshot(seed_time)

    assert DEMO_FIXTURE_VERSION == "demo-shop-v1"
    assert len(snapshot.products) == 32
    assert len(snapshot.selling_options) == 32
    assert {option.product_id for option in snapshot.selling_options} == {
        product.id for product in snapshot.products
    }
    assert all(product.cost_price_paise > 0 for product in snapshot.products)
    assert all(product.default_selling_price_paise > 0 for product in snapshot.products)
    assert all(option.price_paise > 0 for option in snapshot.selling_options)
    assert all(option.kind == "fixed" for option in snapshot.selling_options)

    stock_states = {
        "zero": any(product.stock_base_quantity == 0 for product in snapshot.products),
        "low": any(
            0 < product.stock_base_quantity <= (product.low_stock_threshold or -1)
            for product in snapshot.products
        ),
        "healthy": any(
            product.low_stock_threshold is not None
            and product.stock_base_quantity > product.low_stock_threshold
            for product in snapshot.products
        ),
    }
    assert stock_states == {"zero": True, "low": True, "healthy": True}


def test_demo_snapshot_bills_and_ledger_are_balanced_and_recent() -> None:
    seed_time = datetime(2026, 10, 27, 12, 0, tzinfo=UTC)
    snapshot = build_demo_snapshot(seed_time)

    lines_by_bill = defaultdict(list)
    for line in snapshot.bill_lines:
        lines_by_bill[line.bill_id].append(line)
        assert line.line_total_paise == line.unit_price_paise * line.base_quantity

    assert len(snapshot.bills) >= 3
    assert all(bill.status == "completed" for bill in snapshot.bills)
    assert all(bill.completed_at is not None for bill in snapshot.bills)
    assert all(
        seed_time - timedelta(days=14) <= bill.completed_at <= seed_time
        for bill in snapshot.bills
        if bill.completed_at is not None
    )
    assert all(
        bill.total_paise == sum(line.line_total_paise for line in lines_by_bill[bill.id])
        for bill in snapshot.bills
    )

    ledger_by_product: dict[uuid.UUID, int] = defaultdict(int)
    for entry in snapshot.ledger_entries:
        ledger_by_product[entry.product_id] += entry.delta_base_quantity
    assert {
        product.id: product.stock_base_quantity for product in snapshot.products
    } == ledger_by_product


def test_demo_product_ids_are_stable_for_barcode() -> None:
    expected = uuid.UUID("ff17fe1b-8ebb-5b49-b215-66984422e6f1")

    assert demo_product_id("8901719134845") == expected
    assert build_demo_snapshot(datetime(2026, 10, 27, tzinfo=UTC)).products[0].id == expected


def test_demo_snapshot_ids_are_scoped_to_each_store() -> None:
    seed_time = datetime(2026, 10, 27, tzinfo=UTC)
    first = build_demo_snapshot(seed_time, store_id=uuid.UUID(int=1))
    second = build_demo_snapshot(seed_time, store_id=uuid.UUID(int=2))

    assert {product.id for product in first.products}.isdisjoint(
        product.id for product in second.products
    )
