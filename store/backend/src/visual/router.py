import logging

from fastapi import APIRouter, Depends, File, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.concurrency import run_in_threadpool

from src.catalog.image_processing import MAX_RAW_BYTES, process_image
from src.shared.config import get_settings
from src.shared.database import get_db_session
from src.shared.errors import InvalidImageException, MatchingUnavailableException
from src.stores.dependencies import TenantContext, require_permission
from src.visual.deps import get_embedder
from src.visual.embedder import ImageEmbedder
from src.visual.matcher import match
from src.visual.schemas import ProductMatchItem, ProductMatchResponse

logger = logging.getLogger(__name__)

visual_router = APIRouter(prefix="/api/v1", tags=["visual"])


@visual_router.post("/product-matches", response_model=ProductMatchResponse)
async def product_matches(
    file: UploadFile = File(...),
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
    embedder: ImageEmbedder | None = Depends(get_embedder),
) -> ProductMatchResponse:
    if embedder is None:
        raise MatchingUnavailableException()
    raw = await file.read(MAX_RAW_BYTES + 1)
    if len(raw) > MAX_RAW_BYTES:
        raise InvalidImageException("Image is larger than 5 MB")
    processed = await run_in_threadpool(process_image, raw)
    try:
        results = await match(
            db,
            embedder,
            tenant.store_id,
            processed.content,
            k=5,
            min_score=get_settings().MATCH_MIN_SCORE,
        )
    except Exception:
        logger.exception("Product matching failed")
        raise MatchingUnavailableException() from None
    return ProductMatchResponse(
        model_id=embedder.model_id,
        matches=[
            ProductMatchItem(
                product_id=m.product_id,
                name=m.name,
                primary_image_id=m.primary_image_id,
                score=m.score,
            )
            for m in results
        ],
    )
