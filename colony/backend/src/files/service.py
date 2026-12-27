"""Photo storage. Interface fixed by the foundation; other modules call only these."""

import asyncio
from collections.abc import Collection
from uuid import UUID, uuid4

from sqlalchemy import ColumnElement, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.files.images import to_clean_jpeg
from src.files.models import StoredFile
from src.files.storage import get_storage
from src.shared.errors import Unprocessable
from src.shared.jobs import enqueue
from src.shared.models import utc_now

DELETE_JOB = "delete_stored_file"


def _live(society_id: UUID, file_ids: Collection[UUID]) -> tuple[ColumnElement[bool], ...]:
    return (
        StoredFile.society_id == society_id,
        StoredFile.id.in_(file_ids),
        StoredFile.deleted_at.is_(None),
    )


def save_bytes(key: str, data: bytes) -> None:
    get_storage().save(key, data)


def delete_bytes(key: str) -> None:
    get_storage().delete(key)


def _link(key: str) -> str:
    return get_storage().link(key)


async def store_image(
    db: AsyncSession, *, society_id: UUID, purpose: str, data: bytes, user_id: UUID | None
) -> StoredFile:
    """Check, re-encode to JPEG (drops location data) and save an image. Does not commit."""
    jpeg = await asyncio.to_thread(to_clean_jpeg, data)
    stored = StoredFile(
        society_id=society_id,
        purpose=purpose,
        storage_key=f"{society_id}/{purpose}/{uuid4()}.jpg",
        content_type="image/jpeg",
        size_bytes=len(jpeg),
        uploaded_by_user_id=user_id,
    )
    db.add(stored)
    await db.flush()
    await asyncio.to_thread(save_bytes, stored.storage_key, jpeg)
    return stored


async def require_files(
    db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID], purpose: str, user_id: UUID
) -> None:
    """Raise Unprocessable("invalid_file") unless every file is live, in this society, of this
    purpose and uploaded by this user."""
    wanted = set(file_ids)
    if not wanted:
        return
    found = await db.scalar(
        select(func.count())
        .select_from(StoredFile)
        .where(
            *_live(society_id, wanted),
            StoredFile.purpose == purpose,
            StoredFile.uploaded_by_user_id == user_id,
        )
    )
    if found != len(wanted):
        raise Unprocessable("invalid_file", "A photo cannot be used here")


async def file_links(
    db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]
) -> dict[UUID, str]:
    """Links that expire after 10 minutes. Deleted or unknown files are left out."""
    if not file_ids:
        return {}
    rows = (
        await db.execute(
            select(StoredFile.id, StoredFile.storage_key).where(*_live(society_id, file_ids))
        )
    ).all()
    links = await asyncio.gather(*(asyncio.to_thread(_link, row.storage_key) for row in rows))
    return {row.id: link for row, link in zip(rows, links, strict=True)}


async def delete_files(db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]) -> None:
    """Mark files deleted and queue removal of the stored bytes. Does not commit."""
    if not file_ids:
        return
    keys = await db.scalars(
        update(StoredFile)
        .where(*_live(society_id, file_ids))
        .values(deleted_at=utc_now())
        .returning(StoredFile.storage_key)
    )
    for key in keys:
        enqueue(db, DELETE_JOB, {"storage_key": key})
