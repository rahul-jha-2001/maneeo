import logging
import os
from functools import lru_cache

from src.shared.config import get_settings
from src.visual.embedder import ImageEmbedder, OnnxEmbedder

logger = logging.getLogger(__name__)


@lru_cache
def _load(path: str) -> OnnxEmbedder:
    return OnnxEmbedder(path)


def get_embedder() -> ImageEmbedder | None:
    """The configured embedder, or None when the model is missing or unreadable.

    Callers treat None as "suggestions unavailable"; it must never break billing.
    """
    path = get_settings().EMBEDDING_MODEL_PATH
    if not path or not os.path.exists(path):
        return None
    try:
        return _load(path)
    except Exception:
        logger.exception("Could not load embedding model at %s", path)
        return None
