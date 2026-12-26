import base64
import uuid
from collections.abc import Awaitable, Callable
from typing import Final, cast

from sqlalchemy import and_, select, text
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload
from sqlalchemy.orm.attributes import InstrumentedAttribute

from src.catalog.image_models import ProductImage
from src.catalog.image_service import ProductImageService
from src.catalog.models import Product
from src.catalog.schemas import ProductResponse, SellingOptionKind
from src.catalog.service import _active_barcodes
from src.shared.database import async_session_factory
from src.shared.models import utc_now
from src.sync.models import StoreSyncState
from src.sync.schemas import (
    CatalogProductSnapshot,
    CatalogSnapshotResponse,
    EmbeddingEncoding,
    EmbeddingModelDescriptor,
    EmbeddingSnapshotItem,
    EmbeddingSnapshotResponse,
    SellingOptionSnapshot,
    StockSnapshotItem,
    StockSnapshotResponse,
    SyncManifestResponse,
)
from src.visual.embedder import EMBEDDING_DIM, MODEL_ID
from src.visual.matcher import _has_active_barcode

_EMBEDDING_ENCODING: Final[EmbeddingEncoding] = "float32_le_base64"

# Revisions start at 1; a store that has never committed a mutation has no state
# row yet, so snapshots report revision 1 rather than failing.
_INITIAL_REVISION: Final[int] = 1

_REPEATABLE_READ: Final[str] = "SET TRANSACTION ISOLATION LEVEL REPEATABLE READ"


async def _snapshot_seam() -> None:
    """Test seam awaited between the revision read and the row read.

    Production is a no-op: the revision and rows are read in one
    ``REPEATABLE READ`` transaction, so they describe a single database
    snapshot. The race test replaces this to hold a snapshot open while a
    concurrent mutation commits.
    """
    return None


async def _read_snapshot[RowT](
    store_id: uuid.UUID,
    revision_column: InstrumentedAttribute[int],
    load_rows: Callable[[AsyncSession], Awaitable[list[RowT]]],
) -> tuple[int, list[RowT]]:
    """Read one dataset's revision and rows from a single repeatable-read snapshot.

    A fresh session is opened from the shared factory and pinned to
    ``REPEATABLE READ`` before its first query. The revision select establishes
    the transaction snapshot; every row read afterwards therefore describes the
    same database state as the returned revision.
    """
    async with async_session_factory() as session:
        await session.execute(text(_REPEATABLE_READ))
        revision = await session.scalar(
            select(revision_column).where(StoreSyncState.store_id == store_id)
        )
        await _snapshot_seam()
        rows = await load_rows(session)
        return (revision if revision is not None else _INITIAL_REVISION), rows


def _to_catalog_product_snapshot(product: Product) -> CatalogProductSnapshot:
    product_barcode, option_barcodes = _active_barcodes(product)
    return CatalogProductSnapshot(
        id=product.id,
        name=product.name,
        barcode=product_barcode,
        category=product.category,
        hsn_code=product.hsn_code,
        cost_price_paise=product.cost_price_paise,
        cost_basis_base_quantity=product.cost_basis_base_quantity,
        default_selling_price_paise=product.default_selling_price_paise,
        base_unit=product.base_unit,
        low_stock_threshold=product.low_stock_threshold,
        version=product.version,
        is_active=product.is_active,
        deactivated_at=product.deactivated_at,
        created_at=product.created_at,
        updated_at=product.updated_at,
        selling_options=[
            SellingOptionSnapshot(
                id=option.id,
                label=option.label,
                kind=cast(SellingOptionKind, option.kind),
                base_units_per_input_unit=option.base_units_per_input_unit,
                price_paise=option.price_paise,
                priced_base_quantity=option.priced_base_quantity,
                sort_order=option.sort_order,
                version=option.version,
                is_active=option.is_active,
                barcode=option_barcodes.get(option.id),
            )
            for option in sorted(product.selling_options, key=lambda o: (o.sort_order, str(o.id)))
        ],
    )


async def _load_catalog_products(
    session: AsyncSession, store_id: uuid.UUID
) -> list[CatalogProductSnapshot]:
    products = (
        await session.scalars(
            select(Product)
            .options(
                selectinload(Product.selling_options),
                selectinload(Product.barcode_assignments),
            )
            .where(Product.store_id == store_id)
            .order_by(Product.id)
        )
    ).all()
    snapshots = [_to_catalog_product_snapshot(product) for product in products]
    # ProductImageService.attach_summary only reads ``id``/``is_active`` and writes
    # ``image_count``/``primary_image_id``; the snapshot models expose the same
    # shape, so reuse it to attach summaries in two bulk queries rather than N+1.
    await ProductImageService.attach_summary(session, cast(list[ProductResponse], snapshots))
    return snapshots


async def _load_stock_items(session: AsyncSession, store_id: uuid.UUID) -> list[StockSnapshotItem]:
    from src.orders.committed import committed_by_product

    rows = (
        await session.execute(
            select(
                Product.id,
                Product.stock_base_quantity,
                Product.version,
                Product.updated_at,
            )
            .where(Product.store_id == store_id)
            .order_by(Product.id)
        )
    ).all()
    committed = await committed_by_product(session, store_id=store_id)
    return [
        StockSnapshotItem(
            product_id=row.id,
            stock_base_quantity=row.stock_base_quantity,
            committed_base_quantity=int(committed.get(row.id, 0)),
            product_version=row.version,
            updated_at=row.updated_at,
        )
        for row in rows
    ]


async def _load_embedding_items(
    session: AsyncSession, store_id: uuid.UUID
) -> list[EmbeddingSnapshotItem]:
    """Select matcher-eligible vectors, excluding image content and thumbnails.

    Mirrors ``visual.matcher.match`` eligibility exactly (active barcode-less
    products with a current-model vector) but performs no embedding or scoring
    and never loads ``content`` or ``thumbnail``. Only the image id, product id,
    and the deferred ``embedding`` bytes are selected; the stored bytes are
    Base64-encoded unchanged.
    """
    rows = (
        await session.execute(
            select(ProductImage.id, ProductImage.product_id, ProductImage.embedding)
            .join(
                Product,
                and_(
                    Product.id == ProductImage.product_id,
                    Product.store_id == ProductImage.store_id,
                ),
            )
            .where(
                ProductImage.store_id == store_id,
                Product.is_active.is_(True),
                ProductImage.embedding.is_not(None),
                ProductImage.embedding_model == MODEL_ID,
                ~_has_active_barcode(Product.id, Product.store_id),
            )
            .order_by(ProductImage.id)
        )
    ).all()
    return [
        EmbeddingSnapshotItem(
            image_id=row.id,
            product_id=row.product_id,
            vector=base64.b64encode(bytes(row.embedding)).decode("ascii"),
        )
        for row in rows
    ]


class SyncService:
    """Store-scoped reads of sync manifest and snapshot data.

    The store is always the already-authorized tenant store; callers never
    choose an arbitrary store id.
    """

    async def get_manifest(
        self,
        db: AsyncSession,
        store_id: uuid.UUID,
    ) -> SyncManifestResponse:
        """Return the current dataset revisions and embedding model descriptor.

        A store without a ``store_sync_states`` row is created defensively at
        revision ``1`` for the already-authorized tenant store, so a freshly
        created store has a stable manifest before its first mutation.
        """
        state = await db.get(StoreSyncState, store_id)
        if state is None:
            state = StoreSyncState(store_id=store_id)
            db.add(state)
            await db.commit()

        return SyncManifestResponse(
            store_id=state.store_id,
            catalog_revision=state.catalog_revision,
            stock_revision=state.stock_revision,
            embedding_revision=state.embedding_revision,
            embedding_model=EmbeddingModelDescriptor(
                id=MODEL_ID,
                dimension=EMBEDDING_DIM,
                encoding=_EMBEDDING_ENCODING,
            ),
            generated_at=utc_now(),
        )

    async def get_catalog_snapshot(self, store_id: uuid.UUID) -> CatalogSnapshotResponse:
        """Return the complete catalogue (active and inactive products/options)."""
        revision, products = await _read_snapshot(
            store_id,
            StoreSyncState.catalog_revision,
            lambda session: _load_catalog_products(session, store_id),
        )
        return CatalogSnapshotResponse(
            store_id=store_id,
            revision=revision,
            products=products,
        )

    async def get_stock_snapshot(self, store_id: uuid.UUID) -> StockSnapshotResponse:
        """Return current stock for every product, active and inactive."""
        revision, items = await _read_snapshot(
            store_id,
            StoreSyncState.stock_revision,
            lambda session: _load_stock_items(session, store_id),
        )
        return StockSnapshotResponse(
            store_id=store_id,
            revision=revision,
            items=items,
        )

    async def get_embedding_snapshot(self, store_id: uuid.UUID) -> EmbeddingSnapshotResponse:
        """Return the store's eligible image vectors at the embedding revision.

        Eligibility mirrors the online matcher: active, barcode-less products
        whose images carry a vector from the advertised model. The revision and
        rows are read in one repeatable-read snapshot. Vector bytes are sent
        exactly as stored (little-endian Float32, Base64 encoded).
        """
        revision, items = await _read_snapshot(
            store_id,
            StoreSyncState.embedding_revision,
            lambda session: _load_embedding_items(session, store_id),
        )
        return EmbeddingSnapshotResponse(
            store_id=store_id,
            revision=revision,
            model_id=MODEL_ID,
            dimension=EMBEDDING_DIM,
            encoding=_EMBEDDING_ENCODING,
            items=items,
        )
