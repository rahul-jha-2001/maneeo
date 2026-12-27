import asyncio
from typing import Any

from sqlalchemy.ext.asyncio import AsyncSession

from src.files.service import DELETE_JOB, delete_bytes
from src.shared.jobs import job_handler


@job_handler(DELETE_JOB)
async def delete_stored_file(db: AsyncSession, payload: dict[str, Any]) -> None:
    await asyncio.to_thread(delete_bytes, payload["storage_key"])
