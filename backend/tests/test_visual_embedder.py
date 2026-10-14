import pytest
from sqlalchemy import text

from src.shared.database import async_session_factory


@pytest.mark.asyncio
async def test_product_images_has_embedding_columns() -> None:
    async with async_session_factory() as session:
        rows = await session.execute(
            text(
                "SELECT column_name, is_nullable FROM information_schema.columns "
                "WHERE table_name = 'product_images' "
                "AND column_name IN ('embedding', 'embedding_model')"
            )
        )
        found = {r[0]: r[1] for r in rows}
    assert found == {"embedding": "YES", "embedding_model": "YES"}
