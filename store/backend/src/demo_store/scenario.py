import uuid
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Literal

from src.demo_store.fixtures import load_demo_source_fixture
from src.imports.schemas import (
    MobileSnapshotImportRequest,
    SnapshotBill,
    SnapshotBillLine,
    SnapshotLedgerEntry,
    SnapshotProduct,
    SnapshotSellingOption,
)
from src.shared.money import price_for_base_quantity

DEMO_FIXTURE_VERSION = "demo-shop-v2"
_DEMO_NAMESPACE = uuid.UUID("c03b4ce9-ef50-5d15-8ab5-f875e4796571")

# Synthetic test data only: (cost paise, sale paise, final stock, low-stock threshold).
_PRODUCT_DATA: tuple[tuple[int, int, int, int], ...] = (
    (400, 500, 38, 8),
    (800, 1000, 3, 5),
    (850, 1000, 0, 4),
    (850, 1000, 24, 6),
    (850, 1000, 19, 5),
    (850, 1000, 4, 5),
    (450, 500, 31, 8),
    (450, 500, 26, 7),
    (1700, 2000, 18, 5),
    (900, 1000, 22, 6),
    (900, 1000, 0, 4),
    (900, 1000, 35, 8),
    (1300, 1500, 28, 7),
    (2400, 2800, 17, 5),
    (15500, 17500, 2, 3),
    (1300, 1500, 16, 4),
    (1700, 2000, 20, 5),
    (5200, 5800, 12, 4),
    (1200, 1500, 23, 6),
    (1700, 2000, 15, 4),
    (1700, 2000, 3, 4),
    (1700, 2000, 21, 5),
    (3400, 4000, 14, 4),
    (1600, 2000, 30, 8),
    (1600, 2000, 0, 5),
    (15000, 17500, 9, 3),
    (850, 1000, 27, 7),
    (6200, 7000, 13, 4),
    (3700, 4500, 11, 3),
    (3200, 4000, 25, 6),
    (850, 1000, 18, 5),
    (1700, 2000, 16, 4),
)

# (days before seeding, [(product index, quantity), ...])
_BILL_DATA: tuple[tuple[int, tuple[tuple[int, int], ...]], ...] = (
    (1, ((0, 3), (12, 2), (18, 2))),
    (3, ((2, 2), (11, 4), (20, 2))),
    (6, ((5, 2), (14, 1), (23, 3))),
    (10, ((10, 2), (24, 2), (29, 3), (31, 1))),
)


@dataclass(frozen=True)
class _ExtraOption:
    label: str
    base_units: int  # base units per input unit, and the quantity the price is for
    price_paise: int
    kind: Literal["measured", "fixed"]


@dataclass(frozen=True)
class _ExtraProduct:
    slug: str
    name: str
    category: str
    base_unit: Literal["piece", "gram", "millilitre"]
    cost_paise: int  # per cost basis: 1 piece, or 1000 g / 1000 ml
    stock: int  # final stock, in base units
    threshold: int
    options: tuple[_ExtraOption, ...]


# Hand-written synthetic products (not Open Food Facts data) that exercise selling options:
# loose items sold by weight, one product in several packs, and cigarettes sold singly or by
# the pack.
_EXTRA_PRODUCTS: tuple[_ExtraProduct, ...] = (
    _ExtraProduct(
        "loose:chawal", "Chawal (Rice)", "Staples", "gram", 5000, 25000, 5000,
        (_ExtraOption("kg", 1000, 6000, "measured"),),
    ),
    _ExtraProduct(
        "loose:cheeni", "Cheeni (Sugar)", "Staples", "gram", 4000, 3000, 5000,
        (_ExtraOption("kg", 1000, 4500, "measured"),),
    ),
    _ExtraProduct(
        "loose:atta", "Atta (Wheat Flour)", "Staples", "gram", 3400, 0, 5000,
        (_ExtraOption("kg", 1000, 4000, "measured"),),
    ),
    _ExtraProduct(
        "packs:toor-dal", "Toor Dal", "Staples", "gram", 14000, 12000, 2000,
        (_ExtraOption("500 g", 500, 8000, "fixed"), _ExtraOption("1 kg", 1000, 15500, "fixed")),
    ),
    _ExtraProduct(
        "packs:amul-taaza", "Amul Taaza Milk", "Dairy", "millilitre", 5000, 20000, 4000,
        (_ExtraOption("500 ml", 500, 2800, "fixed"), _ExtraOption("1 L", 1000, 5400, "fixed")),
    ),
    _ExtraProduct(
        "cigarette:gold-flake-kings", "Gold Flake Kings Cigarette", "Tobacco", "piece", 1500,
        45, 20,
        (
            _ExtraOption("1 cigarette", 1, 1800, "fixed"),
            _ExtraOption("Pack of 10", 10, 17000, "fixed"),
        ),
    ),
)  # fmt: skip

# A bill selling extra products: (days before seeding, [(slug, option label, base quantity)]).
_EXTRA_BILL: tuple[int, tuple[tuple[str, str, int], ...]] = (
    2,
    (
        ("loose:chawal", "kg", 1500),
        ("cigarette:gold-flake-kings", "Pack of 10", 10),
        ("packs:amul-taaza", "1 L", 1000),
    ),
)


def _demo_id(kind: str, value: str, store_id: uuid.UUID | None = None) -> uuid.UUID:
    namespace = uuid.uuid5(_DEMO_NAMESPACE, f"store:{store_id}") if store_id else _DEMO_NAMESPACE
    return uuid.uuid5(namespace, f"{kind}:{value}")


def demo_product_id(barcode: str, store_id: uuid.UUID | None = None) -> uuid.UUID:
    return _demo_id("product", barcode, store_id)


def demo_extra_product_ids(store_id: uuid.UUID | None = None) -> set[uuid.UUID]:
    """Ids of the hand-written products added in demo-shop-v2 (a v1 store lacks them)."""
    return {_demo_id("product", extra.slug, store_id) for extra in _EXTRA_PRODUCTS}


def build_demo_snapshot(
    seed_time: datetime, store_id: uuid.UUID | None = None
) -> MobileSnapshotImportRequest:
    if seed_time.tzinfo is None:
        raise ValueError("seed_time must be timezone-aware")

    source = load_demo_source_fixture()
    if len(source.products) != len(_PRODUCT_DATA):
        raise ValueError("Demo Shop product scenario does not match the source fixture")

    product_created_at = seed_time - timedelta(days=30)
    products: list[SnapshotProduct] = []
    options: list[SnapshotSellingOption] = []
    # Fixture products have one "piece" option each; index i is _PRODUCT_DATA[i].
    piece_options: list[SnapshotSellingOption] = []
    for source_product, (cost, price, stock, threshold) in zip(
        source.products, _PRODUCT_DATA, strict=True
    ):
        product_id = demo_product_id(source_product.barcode, store_id)
        products.append(
            SnapshotProduct(
                id=product_id,
                # The fixture name already carries the pack size ("Parle-G Biscuits
                # 45 g"); appending the pack again printed it twice.
                name=source_product.name,
                barcode=source_product.barcode,
                category=source_product.category,
                cost_price_paise=cost,
                cost_basis_base_quantity=1,
                default_selling_price_paise=price,
                base_unit="piece",
                stock_base_quantity=stock,
                low_stock_threshold=threshold,
                created_at=product_created_at,
                updated_at=seed_time,
            )
        )
        option = SnapshotSellingOption(
            id=_demo_id("option", source_product.barcode, store_id),
            product_id=product_id,
            label="piece",
            base_units_per_input_unit=1,
            price_paise=price,
            priced_base_quantity=1,
            kind="fixed",
        )
        options.append(option)
        piece_options.append(option)

    extra_options: dict[tuple[str, str], SnapshotSellingOption] = {}
    for extra in _EXTRA_PRODUCTS:
        product_id = _demo_id("product", extra.slug, store_id)
        products.append(
            SnapshotProduct(
                id=product_id,
                name=extra.name,
                barcode=None,
                category=extra.category,
                cost_price_paise=extra.cost_paise,
                cost_basis_base_quantity=1 if extra.base_unit == "piece" else 1000,
                default_selling_price_paise=extra.options[0].price_paise,
                base_unit=extra.base_unit,
                stock_base_quantity=extra.stock,
                low_stock_threshold=extra.threshold,
                created_at=product_created_at,
                updated_at=seed_time,
            )
        )
        for sort_order, spec in enumerate(extra.options):
            option = SnapshotSellingOption(
                id=_demo_id("option", f"{extra.slug}:{spec.label}", store_id),
                product_id=product_id,
                label=spec.label,
                base_units_per_input_unit=spec.base_units,
                price_paise=spec.price_paise,
                priced_base_quantity=spec.base_units,
                sort_order=sort_order,
                kind=spec.kind,
            )
            options.append(option)
            extra_options[(extra.slug, spec.label)] = option

    # Every bill as (days before seeding, [(option, base quantity)]).
    bill_specs: list[tuple[int, list[tuple[SnapshotSellingOption, int]]]] = [
        (days_ago, [(piece_options[index], quantity) for index, quantity in line_specs])
        for days_ago, line_specs in _BILL_DATA
    ]
    days_ago, extra_lines = _EXTRA_BILL
    bill_specs.append(
        (days_ago, [(extra_options[(slug, label)], qty) for slug, label, qty in extra_lines])
    )

    products_by_id = {product.id: product for product in products}
    sold_by_product: dict[uuid.UUID, int] = defaultdict(int)
    bills: list[SnapshotBill] = []
    bill_lines: list[SnapshotBillLine] = []
    sale_entries: list[SnapshotLedgerEntry] = []
    for bill_number, (days_ago, line_specs) in enumerate(bill_specs, start=1):
        bill_id = _demo_id("bill", str(bill_number), store_id)
        completed_at = seed_time - timedelta(days=days_ago)
        total_paise = 0
        for line_number, (option, quantity) in enumerate(line_specs, start=1):
            product = products_by_id[option.product_id]
            line_total = price_for_base_quantity(
                base_quantity=quantity,
                price_paise=option.price_paise,
                priced_base_quantity=option.priced_base_quantity,
            )
            bill_lines.append(
                SnapshotBillLine(
                    id=_demo_id("bill-line", f"{bill_number}:{line_number}", store_id),
                    bill_id=bill_id,
                    product_id=product.id,
                    product_name=product.name,
                    selling_option_id=option.id,
                    selling_option_label=option.label,
                    selling_option_kind=option.kind,
                    product_base_unit=product.base_unit,
                    base_units_per_input_unit=option.base_units_per_input_unit,
                    base_quantity=quantity,
                    unit_price_paise=option.price_paise,
                    priced_base_quantity=option.priced_base_quantity,
                    line_total_paise=line_total,
                    created_at=completed_at,
                )
            )
            sale_entries.append(
                SnapshotLedgerEntry(
                    id=_demo_id("sale", f"{bill_number}:{line_number}", store_id),
                    product_id=product.id,
                    delta_base_quantity=-quantity,
                    type="sale",
                    reason=f"Demo bill #{bill_number}",
                    bill_id=bill_id,
                    created_at=completed_at,
                )
            )
            sold_by_product[product.id] += quantity
            total_paise += line_total
        bills.append(
            SnapshotBill(
                id=bill_id,
                number=bill_number,
                status="completed",
                total_paise=total_paise,
                created_at=completed_at,
                updated_at=completed_at,
                completed_at=completed_at,
            )
        )

    opening_entries = [
        demo_opening_entry(
            product,
            product.stock_base_quantity + sold_by_product[product.id],
            product_created_at,
            store_id,
        )
        for product in products
    ]

    return MobileSnapshotImportRequest(
        import_id=_demo_id("import", DEMO_FIXTURE_VERSION, store_id),
        products=products,
        selling_options=options,
        ledger_entries=[*opening_entries, *sale_entries],
        bills=bills,
        bill_lines=bill_lines,
    )


def demo_opening_entry(
    product: SnapshotProduct,
    quantity: int,
    created_at: datetime,
    store_id: uuid.UUID | None = None,
) -> SnapshotLedgerEntry:
    """The opening-stock entry for a demo product (same id whether seeded or topped up)."""
    return SnapshotLedgerEntry(
        id=_demo_id("opening", product.barcode or str(product.id), store_id),
        product_id=product.id,
        delta_base_quantity=quantity,
        type="opening",
        reason="Demo Shop opening stock",
        created_at=created_at,
    )
