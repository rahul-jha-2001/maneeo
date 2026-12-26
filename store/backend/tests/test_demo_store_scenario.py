import uuid
from collections import defaultdict
from datetime import UTC, datetime, timedelta

from src.demo_store.scenario import (
    DEMO_FIXTURE_VERSION,
    build_demo_snapshot,
    demo_extra_product_ids,
    demo_product_id,
)
from src.shared.money import price_for_base_quantity

SEED_TIME = datetime(2026, 10, 27, 12, 0, tzinfo=UTC)

# name -> (base_unit, final stock, {(label, kind, base_units_per_input_unit, price_paise)})
EXTRA_PRODUCTS = {
    "Chawal (Rice)": ("gram", 25000, {("kg", "measured", 1000, 6000)}),
    "Cheeni (Sugar)": ("gram", 3000, {("kg", "measured", 1000, 4500)}),
    "Atta (Wheat Flour)": ("gram", 0, {("kg", "measured", 1000, 4000)}),
    "Toor Dal": ("gram", 12000, {("500 g", "fixed", 500, 8000), ("1 kg", "fixed", 1000, 15500)}),
    "Amul Taaza Milk": (
        "millilitre",
        20000,
        {("500 ml", "fixed", 500, 2800), ("1 L", "fixed", 1000, 5400)},
    ),
    "Gold Flake Kings Cigarette": (
        "piece",
        45,
        {("1 cigarette", "fixed", 1, 1800), ("Pack of 10", "fixed", 10, 17000)},
    ),
}


def test_demo_snapshot_has_complete_priced_catalog_and_stock_states() -> None:
    seed_time = datetime(2026, 10, 27, 12, 0, tzinfo=UTC)
    snapshot = build_demo_snapshot(seed_time)

    assert DEMO_FIXTURE_VERSION == "demo-shop-v2"
    assert len(snapshot.products) == 38
    assert len(snapshot.selling_options) == 41
    assert {option.product_id for option in snapshot.selling_options} == {
        product.id for product in snapshot.products
    }
    assert all(product.cost_price_paise > 0 for product in snapshot.products)
    assert all(product.default_selling_price_paise > 0 for product in snapshot.products)
    assert all(option.price_paise > 0 for option in snapshot.selling_options)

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
        assert line.line_total_paise == price_for_base_quantity(
            base_quantity=line.base_quantity,
            price_paise=line.unit_price_paise,
            priced_base_quantity=line.priced_base_quantity,
        )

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


def test_extra_products_have_their_selling_options() -> None:
    snapshot = build_demo_snapshot(SEED_TIME)
    by_name = {product.name: product for product in snapshot.products}
    options_by_product = defaultdict(set)
    for option in snapshot.selling_options:
        assert option.base_units_per_input_unit == option.priced_base_quantity
        options_by_product[option.product_id].add(
            (option.label, option.kind, option.base_units_per_input_unit, option.price_paise)
        )

    for name, (base_unit, stock, options) in EXTRA_PRODUCTS.items():
        product = by_name[name]
        assert product.barcode is None
        assert product.base_unit == base_unit
        assert product.stock_base_quantity == stock
        assert options_by_product[product.id] == options
        first_price = min(options, key=lambda o: o[2])[3]
        assert product.default_selling_price_paise == first_price
        assert product.cost_basis_base_quantity == (1 if base_unit == "piece" else 1000)


def test_bill_lines_carry_their_own_option() -> None:
    snapshot = build_demo_snapshot(SEED_TIME)
    products = {product.id: product for product in snapshot.products}
    options = {option.id: option for option in snapshot.selling_options}
    for line in snapshot.bill_lines:
        option = options[line.selling_option_id]
        assert option.product_id == line.product_id
        assert line.selling_option_label == option.label
        assert line.selling_option_kind == option.kind
        assert line.product_base_unit == products[line.product_id].base_unit
        assert line.base_units_per_input_unit == option.base_units_per_input_unit
        assert line.unit_price_paise == option.price_paise
        assert line.priced_base_quantity == option.priced_base_quantity


def test_a_demo_bill_sells_loose_rice_a_cigarette_pack_and_milk() -> None:
    snapshot = build_demo_snapshot(SEED_TIME)
    sold = {
        (line.product_name, line.selling_option_label, line.base_quantity, line.line_total_paise)
        for line in snapshot.bill_lines
    }
    assert {
        ("Chawal (Rice)", "kg", 1500, 9000),
        ("Gold Flake Kings Cigarette", "Pack of 10", 10, 17000),
        ("Amul Taaza Milk", "1 L", 1000, 5400),
    } <= sold
    assert len(snapshot.bills) == 5


def test_extra_product_ids_are_stable_and_per_store() -> None:
    store = uuid.UUID(int=7)
    snapshot = build_demo_snapshot(SEED_TIME, store_id=store)
    extras = {product.id for product in snapshot.products if product.name in EXTRA_PRODUCTS}

    assert demo_extra_product_ids(store) == extras
    assert len(extras) == len(EXTRA_PRODUCTS)
    assert demo_extra_product_ids(store) == demo_extra_product_ids(store)
    assert demo_extra_product_ids(uuid.UUID(int=8)).isdisjoint(extras)
