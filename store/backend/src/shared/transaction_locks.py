import hashlib
import struct
from collections.abc import Iterable

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession


def text_to_advisory_lock_id(value: str) -> int:
    digest = hashlib.sha256(value.encode("utf-8")).digest()[:8]
    (val,) = struct.unpack(">q", digest)
    return int(val)


async def acquire_text_advisory_locks(db: AsyncSession, values: Iterable[str]) -> None:
    unique_lock_ids = sorted({text_to_advisory_lock_id(v) for v in values if v})
    for lock_id in unique_lock_ids:
        await db.execute(
            text("SELECT pg_advisory_xact_lock(:lock_id)"),
            {"lock_id": lock_id},
        )
