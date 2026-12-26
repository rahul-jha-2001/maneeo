import logging
import uuid
from dataclasses import dataclass
from typing import Any

import numpy as np
from sqlalchemy import and_, exists, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker
from starlette.concurrency import run_in_threadpool

from src.barcodes.models import StoreBarcodeAssignment
from src.catalog.image_models import ProductImage
from src.catalog.models import Product
from src.sync.revisions import flush_sync_changes, mark_sync_changed
from src.visual.embedder import ImageEmbedder, pack_vector, unpack_vector

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class Match:
    product_id: uuid.UUID
    score: float
    name: str = ""
    primary_image_id: uuid.UUID | None = None


def _has_active_barcode(product_id: Any, store_id: Any) -> Any:
    """EXISTS(active barcode assignment, generic or pack level) for a product."""
    return exists().where(
        StoreBarcodeAssignment.product_id == product_id,
        StoreBarcodeAssignment.store_id == store_id,
        StoreBarcodeAssignment.is_active.is_(True),
    )


async def is_barcodeless(db: AsyncSession, store_id: uuid.UUID, product_id: uuid.UUID) -> bool:
    """True when the product has no active barcode assignment (generic or pack level)."""
    has_barcode = await db.scalar(select(_has_active_barcode(product_id, store_id)))
    return not bool(has_barcode)


async def index_image(
    session_factory: async_sessionmaker[AsyncSession],
    embedder: ImageEmbedder,
    image_id: uuid.UUID,
) -> bool:
    """Embed one photo if its product is barcode-less. Never raises.

    No database connection is held while the model runs: the content is read in one
    short session and the vector is written in another.
    """
    try:
        async with session_factory() as db:
            row = (
                await db.execute(
                    select(ProductImage.product_id, ProductImage.store_id).where(
                        ProductImage.id == image_id
                    )
                )
            ).first()
            if row is None or not await is_barcodeless(db, row.store_id, row.product_id):
                return False
            store_id = row.store_id
            content = await db.scalar(
                select(ProductImage.content).where(ProductImage.id == image_id)
            )
        if content is None:
            return False
        vector = await run_in_threadpool(embedder.embed, bytes(content))
        async with session_factory() as db:
            await db.execute(
                update(ProductImage)
                .where(ProductImage.id == image_id)
                .values(embedding=pack_vector(vector), embedding_model=embedder.model_id)
            )
            mark_sync_changed(db, store_id, "embeddings")
            await flush_sync_changes(db)
            await db.commit()
        return True
    except Exception:
        logger.exception("Embedding photo %s failed", image_id)
        return False


async def index_product(
    session_factory: async_sessionmaker[AsyncSession],
    embedder: ImageEmbedder,
    store_id: uuid.UUID,
    product_id: uuid.UUID,
) -> int:
    """Embed this product's photos that have no current embedding. Never raises."""
    try:
        async with session_factory() as db:
            if not await is_barcodeless(db, store_id, product_id):
                return 0
            image_ids = (
                await db.scalars(
                    select(ProductImage.id)
                    .where(
                        ProductImage.product_id == product_id,
                        ProductImage.store_id == store_id,
                        (ProductImage.embedding.is_(None))
                        | (ProductImage.embedding_model != embedder.model_id),
                    )
                    .order_by(ProductImage.position)
                )
            ).all()
        done = 0
        for image_id in image_ids:
            if await index_image(session_factory, embedder, image_id):
                done += 1
        return done
    except Exception:
        logger.exception("Embedding photos of product %s failed", product_id)
        return 0


async def match(
    db: AsyncSession,
    embedder: ImageEmbedder,
    store_id: uuid.UUID,
    data: bytes,
    k: int,
    min_score: float,
) -> list[Match]:
    """Rank the store's embedded barcode-less products against an image. Read-only."""
    query = np.asarray(await run_in_threadpool(embedder.embed, data), dtype=np.float32)
    rows = (
        await db.execute(
            select(ProductImage.product_id, Product.name, ProductImage.embedding)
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
                ProductImage.embedding_model == embedder.model_id,
                ~_has_active_barcode(Product.id, Product.store_id),
            )
        )
    ).all()

    best: dict[uuid.UUID, float] = {}
    names: dict[uuid.UUID, str] = {}
    for product_id, name, raw in rows:
        if raw is None:
            continue
        vector = unpack_vector(bytes(raw))
        if vector.shape[0] != query.shape[0]:
            continue
        score = float(np.dot(query, vector))
        names[product_id] = name
        if score > best.get(product_id, -2.0):
            best[product_id] = score

    ranked = sorted(best.items(), key=lambda item: item[1], reverse=True)
    top = [(p, s) for p, s in ranked if s >= min_score][:k]
    if not top:
        return []
    primary_rows = (
        await db.execute(
            select(ProductImage.product_id, ProductImage.id).where(
                ProductImage.store_id == store_id,
                ProductImage.product_id.in_([p for p, _ in top]),
                ProductImage.position == 0,
            )
        )
    ).all()
    primary = dict(primary_rows)
    return [
        Match(product_id=p, score=s, name=names[p], primary_image_id=primary.get(p)) for p, s in top
    ]
