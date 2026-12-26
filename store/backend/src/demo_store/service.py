import datetime
import uuid
from typing import Literal

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill, BillLine
from src.catalog.image_models import ProductImage
from src.catalog.image_service import ProductImageService
from src.catalog.models import Product, SellingOption
from src.demo_store.fixtures import load_demo_source_fixture
from src.demo_store.scenario import (
    build_demo_snapshot,
    demo_extra_product_ids,
    demo_opening_entry,
)
from src.demo_store.schemas import DemoStoreSeedResponse
from src.identity.dependencies import AuthenticatedUser
from src.imports.schemas import MobileSnapshotImportRequest
from src.imports.service import ImportService
from src.inventory.models import InventoryLedgerEntry
from src.shared.config import Settings
from src.shared.errors import AppException, ConflictException
from src.shared.transaction_locks import acquire_text_advisory_locks
from src.stores.dependencies import ALL_PERMISSIONS, TenantContext
from src.stores.join_code import generate_join_code
from src.stores.models import Store, StoreMembership
from src.sync.revisions import flush_sync_changes, mark_sync_changed

_DEMO_STORE_NAMESPACE = uuid.UUID("5751ffbb-09e8-5196-b654-4f05ae156b02")


def demo_store_id(firebase_uid: str) -> uuid.UUID:
    return uuid.uuid5(_DEMO_STORE_NAMESPACE, firebase_uid)


class DemoStoreService:
    @staticmethod
    async def seed(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
        settings: Settings,
        idempotency_key: uuid.UUID,
    ) -> DemoStoreSeedResponse:
        if (
            not settings.DEMO_STORE_SEEDING_ENABLED
            or auth_user.firebase_uid not in settings.DEMO_STORE_ALLOWED_FIREBASE_UIDS
        ):
            raise AppException(
                code="demo_store_unavailable",
                message="Demo Store seeding is not available for this account",
                status_code=403,
            )

        await acquire_text_advisory_locks(db, [f"demo-store:{auth_user.firebase_uid}"])
        store_id = demo_store_id(auth_user.firebase_uid)
        store = await db.get(Store, store_id)
        action: Literal["created", "existing"] = "existing"
        membership: StoreMembership | None
        if store is None:
            store = Store(
                id=store_id,
                name="Maneeo Demo Shop",
                currency_code="INR",
                store_type="kirana_grocery",
                join_code=await DemoStoreService._unused_join_code(db),
            )
            membership = StoreMembership(
                id=uuid.uuid5(_DEMO_STORE_NAMESPACE, f"membership:{auth_user.firebase_uid}"),
                store_id=store_id,
                user_id=auth_user.id,
                membership_type="owner",
                status="active",
                version=1,
            )
            db.add_all([store, membership])
            await db.flush()
            action = "created"
        else:
            membership = await db.scalar(
                select(StoreMembership).where(
                    StoreMembership.store_id == store_id,
                    StoreMembership.user_id == auth_user.id,
                    StoreMembership.membership_type == "owner",
                )
            )
            if membership is None:
                raise ConflictException(
                    code="demo_store_identity_conflict",
                    message="The reserved Demo Store identifier is already in use",
                )
        assert membership is not None

        tenant = TenantContext(
            store=store,
            membership=membership,
            user=auth_user,
            is_owner=True,
            role_codes=frozenset({"owner"}),
            permissions=ALL_PERMISSIONS,
        )
        snapshot = build_demo_snapshot(datetime.datetime.now(datetime.UTC), store_id=store_id)
        product_ids = {product.id for product in snapshot.products}
        existing_ids = set(await db.scalars(select(Product.id).where(Product.store_id == store_id)))
        if existing_ids and existing_ids != product_ids:
            extra_ids = demo_extra_product_ids(store_id)
            if existing_ids != product_ids - extra_ids:
                raise ConflictException(
                    code="demo_store_not_empty",
                    message="The Demo Store already contains different catalog data",
                )
            # A store seeded before the v2 products existed: add only those.
            await DemoStoreService._top_up(db, store_id, auth_user.id, snapshot, extra_ids)
        if not existing_ids:
            await ImportService.import_mobile_snapshot(
                db=db,
                tenant=tenant,
                request=snapshot,
                idempotency_key=idempotency_key,
            )

        fixture = load_demo_source_fixture()
        for barcode, image in fixture.images.items():
            await ProductImageService.upload(
                db=db,
                tenant=tenant,
                product_id=next(
                    product.id for product in snapshot.products if product.barcode == barcode
                ),
                raw=image.path.read_bytes(),
            )

        products_count = await db.scalar(
            select(func.count(Product.id)).where(Product.store_id == store_id)
        )
        images_count = await db.scalar(
            select(func.count(ProductImage.id)).where(ProductImage.store_id == store_id)
        )
        ledger_entries_count = await db.scalar(
            select(func.count(InventoryLedgerEntry.id)).where(
                InventoryLedgerEntry.store_id == store_id
            )
        )
        bills_count = await db.scalar(select(func.count(Bill.id)).where(Bill.store_id == store_id))
        bill_lines_count = await db.scalar(
            select(func.count(BillLine.id)).where(BillLine.store_id == store_id)
        )
        return DemoStoreSeedResponse(
            store_id=store_id,
            action=action,
            products_count=products_count or 0,
            images_count=images_count or 0,
            ledger_entries_count=ledger_entries_count or 0,
            bills_count=bills_count or 0,
            bill_lines_count=bill_lines_count or 0,
        )

    @staticmethod
    async def _top_up(
        db: AsyncSession,
        store_id: uuid.UUID,
        actor_user_id: uuid.UUID,
        snapshot: MobileSnapshotImportRequest,
        product_ids: set[uuid.UUID],
    ) -> None:
        """Add the given demo products with their options and opening stock.

        No bills: the products start at their seeded stock. Existing products, stock and
        bills are untouched.
        """
        for product in snapshot.products:
            if product.id not in product_ids:
                continue
            db.add(
                Product(
                    id=product.id,
                    store_id=store_id,
                    barcode=product.barcode,
                    name=product.name,
                    category=product.category,
                    cost_price_paise=product.cost_price_paise,
                    cost_basis_base_quantity=product.cost_basis_base_quantity,
                    default_selling_price_paise=product.default_selling_price_paise,
                    base_unit=product.base_unit,
                    stock_base_quantity=product.stock_base_quantity,
                    low_stock_threshold=product.low_stock_threshold,
                    created_at=product.created_at,
                    updated_at=product.updated_at,
                )
            )
        await db.flush()
        for option in snapshot.selling_options:
            if option.product_id not in product_ids:
                continue
            assert option.kind is not None  # the scenario always sets it
            db.add(
                SellingOption(
                    id=option.id,
                    store_id=store_id,
                    product_id=option.product_id,
                    label=option.label,
                    base_units_per_input_unit=option.base_units_per_input_unit,
                    price_paise=option.price_paise,
                    priced_base_quantity=option.priced_base_quantity,
                    sort_order=option.sort_order,
                    kind=option.kind,
                    is_active=True,
                )
            )
        for product in snapshot.products:
            if product.id not in product_ids:
                continue
            assert product.created_at is not None
            entry = demo_opening_entry(
                product, product.stock_base_quantity, product.created_at, store_id
            )
            db.add(
                InventoryLedgerEntry(
                    id=entry.id,
                    store_id=store_id,
                    product_id=entry.product_id,
                    delta_base_quantity=entry.delta_base_quantity,
                    type=entry.type,
                    reason=entry.reason,
                    actor_user_id=actor_user_id,
                    created_at=entry.created_at,
                )
            )
        await db.flush()
        mark_sync_changed(db, store_id, "catalog", "stock")
        await flush_sync_changes(db)
        await db.commit()

    @staticmethod
    async def _unused_join_code(db: AsyncSession) -> str:
        for _ in range(20):
            candidate = generate_join_code()
            exists = await db.scalar(select(Store.id).where(Store.join_code == candidate))
            if exists is None:
                return candidate
        raise ConflictException(message="Could not allocate a Demo Store join code")
