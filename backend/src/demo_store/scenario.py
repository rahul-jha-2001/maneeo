import uuid
from collections import defaultdict
from datetime import datetime, timedelta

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

DEMO_FIXTURE_VERSION = "demo-shop-v1"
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


def _demo_id(kind: str, value: str, store_id: uuid.UUID | None = None) -> uuid.UUID:
    namespace = uuid.uuid5(_DEMO_NAMESPACE, f"store:{store_id}") if store_id else _DEMO_NAMESPACE
    return uuid.uuid5(namespace, f"{kind}:{value}")


def demo_product_id(barcode: str, store_id: uuid.UUID | None = None) -> uuid.UUID:
    return _demo_id("product", barcode, store_id)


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
    for source_product, (cost, price, stock, threshold) in zip(
        source.products, _PRODUCT_DATA, strict=True
    ):
        product_id = demo_product_id(source_product.barcode, store_id)
        products.append(
            SnapshotProduct(
                id=product_id,
                name=f"{source_product.name} — {source_product.pack}",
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
        options.append(
            SnapshotSellingOption(
                id=_demo_id("option", source_product.barcode, store_id),
                product_id=product_id,
                label="piece",
                base_units_per_input_unit=1,
                price_paise=price,
                priced_base_quantity=1,
                kind="fixed",
            )
        )

    sold_by_product: dict[uuid.UUID, int] = defaultdict(int)
    bills: list[SnapshotBill] = []
    bill_lines: list[SnapshotBillLine] = []
    sale_entries: list[SnapshotLedgerEntry] = []
    for bill_number, (days_ago, line_specs) in enumerate(_BILL_DATA, start=1):
        bill_id = _demo_id("bill", str(bill_number), store_id)
        completed_at = seed_time - timedelta(days=days_ago)
        total_paise = 0
        for line_number, (product_index, quantity) in enumerate(line_specs, start=1):
            product = products[product_index]
            option = options[product_index]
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
                    selling_option_kind="fixed",
                    product_base_unit="piece",
                    base_units_per_input_unit=1,
                    base_quantity=quantity,
                    unit_price_paise=option.price_paise,
                    priced_base_quantity=1,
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
        SnapshotLedgerEntry(
            id=_demo_id("opening", product.barcode or str(product.id), store_id),
            product_id=product.id,
            delta_base_quantity=product.stock_base_quantity + sold_by_product[product.id],
            type="opening",
            reason="Demo Shop opening stock",
            created_at=product_created_at,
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
