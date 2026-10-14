import pytest
from sqlalchemy import text

from src.shared.database import async_session_factory


@pytest.mark.asyncio
async def test_product_images_table_has_expected_constraints() -> None:
    async with async_session_factory() as session:
        rows = await session.execute(
            text(
                "SELECT conname FROM pg_constraint "
                "WHERE conrelid = 'product_images'::regclass"
            )
        )
        names = {r[0] for r in rows}
    assert "uq_product_images_product_sha" in names
    assert "uq_product_images_product_position" in names
    assert "fk_product_images_product_store" in names
    assert "chk_product_images_position_range" in names
