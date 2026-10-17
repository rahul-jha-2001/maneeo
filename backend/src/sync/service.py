import uuid
from typing import Final

from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.models import utc_now
from src.sync.models import StoreSyncState
from src.sync.schemas import EmbeddingEncoding, EmbeddingModelDescriptor, SyncManifestResponse
from src.visual.embedder import EMBEDDING_DIM, MODEL_ID

_EMBEDDING_ENCODING: Final[EmbeddingEncoding] = "float32_le_base64"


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
