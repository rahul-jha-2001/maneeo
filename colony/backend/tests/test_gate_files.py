"""Stands in for src/files/service.py, which another part of the product provides."""

from collections.abc import Collection
from typing import Any
from uuid import UUID, uuid4

from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service
from src.files.models import StoredFile


def fake_files(monkeypatch: Any) -> dict[UUID, bool]:
    """File id -> deleted."""
    stored: dict[UUID, bool] = {}

    async def store_image(
        db: AsyncSession, *, society_id: UUID, purpose: str, data: bytes, user_id: UUID | None
    ) -> StoredFile:
        row = StoredFile(
            id=uuid4(),
            society_id=society_id,
            purpose=purpose,
            storage_key=f"{society_id}/{purpose}/{uuid4()}.jpg",
            content_type="image/jpeg",
            size_bytes=len(data),
            uploaded_by_user_id=user_id,
        )
        db.add(row)
        await db.flush()
        stored[row.id] = False
        return row

    async def file_links(
        db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]
    ) -> dict[UUID, str]:
        return {i: f"https://files.test/{i}" for i in file_ids if not stored.get(i, True)}

    async def delete_files(
        db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]
    ) -> None:
        for file_id in file_ids:
            stored[file_id] = True

    monkeypatch.setattr(service, "store_image", store_image)
    monkeypatch.setattr(service, "file_links", file_links)
    monkeypatch.setattr(service, "delete_files", delete_files)
    return stored
