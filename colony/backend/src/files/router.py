import asyncio
from typing import Literal

from fastapi import APIRouter, Depends, Response, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

from src.files.images import check_size
from src.files.service import file_links, store_image
from src.files.storage import LocalStorage, get_storage
from src.properties.access import Access, get_access
from src.shared.database import get_db_session
from src.shared.errors import Forbidden, NotFound
from src.shared.schemas import PhotoLink

router = APIRouter(prefix="/api", tags=["files"])

_CHUNK_BYTES = 64 * 1024


async def _read_within_limit(file: UploadFile) -> bytes:
    data = bytearray()
    while chunk := await file.read(_CHUNK_BYTES):
        data += chunk
        check_size(len(data))
    return bytes(data)


@router.post("/societies/{society_id}/files", response_model=PhotoLink, status_code=201)
async def upload_file(
    file: UploadFile,
    purpose: Literal["request", "notice", "chat", "expense", "daily_help"],
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PhotoLink:
    """JPEG, PNG or WebP up to 5 MB. Gate photos use POST /api/gate/visits/{id}/photo."""
    if not (access.is_office or access.memberships or access.occupancies):
        raise Forbidden("not_allowed", "You cannot add photos here")
    if purpose == "notice" and not (access.is_office or access.secretary_block_ids):
        raise Forbidden("not_allowed", "Only the office can add photos to a notice")
    if purpose == "daily_help" and not access.is_office:
        raise Forbidden("office_only", "Only the office can do this")
    if purpose == "expense" and not access.roles & {"admin", "treasurer"}:
        raise Forbidden("money_only", "Only the admin or treasurer can do this")
    stored = await store_image(
        db,
        society_id=access.society.id,
        purpose=purpose,
        data=await _read_within_limit(file),
        user_id=access.user.id,
    )
    links = await file_links(db, society_id=access.society.id, file_ids=[stored.id])
    await db.commit()
    return PhotoLink(id=stored.id, url=links[stored.id])


@router.get("/files/raw/{storage_key:path}", include_in_schema=False)
async def read_local_file(storage_key: str, expires: int, signature: str) -> Response:
    """Serves local-disk files (development and tests) for links made by file_links."""
    storage = get_storage()
    if not isinstance(storage, LocalStorage):
        raise NotFound("file_not_found", "File not found")
    storage.check_link(storage_key, expires, signature)
    return Response(
        await asyncio.to_thread(storage.read, storage_key),
        media_type="image/jpeg",
        headers={"Cache-Control": "private, max-age=600", "X-Content-Type-Options": "nosniff"},
    )
