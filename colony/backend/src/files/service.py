"""Photo storage. Interface fixed by the foundation; other modules call only these."""

from collections.abc import Collection
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from src.files.models import StoredFile


async def store_image(
    db: AsyncSession, *, society_id: UUID, purpose: str, data: bytes, user_id: UUID | None
) -> StoredFile:
    """Check, re-encode to JPEG (drops location data) and save an image. Does not commit."""
    raise NotImplementedError


async def require_files(
    db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID], purpose: str, user_id: UUID
) -> None:
    """Raise Unprocessable("invalid_file") unless every file is live, in this society, of this
    purpose and uploaded by this user."""
    raise NotImplementedError


async def file_links(
    db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]
) -> dict[UUID, str]:
    """Links that expire after 10 minutes. Deleted or unknown files are left out."""
    raise NotImplementedError


async def delete_files(db: AsyncSession, *, society_id: UUID, file_ids: Collection[UUID]) -> None:
    """Mark files deleted and queue removal of the stored bytes. Does not commit."""
    raise NotImplementedError
