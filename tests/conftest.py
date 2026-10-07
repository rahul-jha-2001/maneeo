import pytest_asyncio
from sqlalchemy import text

from src.shared.database import async_session_factory


@pytest_asyncio.fixture(autouse=True)
async def clean_database() -> None:
    async with async_session_factory() as session:
        await session.execute(
            text(
                "TRUNCATE TABLE store_memberships, device_sessions, "
                "idempotency_records, stores, users CASCADE"
            )
        )
        await session.commit()
