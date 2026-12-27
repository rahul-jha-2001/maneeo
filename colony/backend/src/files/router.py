from typing import Literal

from fastapi import APIRouter, Depends, Response, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access, get_access
from src.shared.database import get_db_session
from src.shared.schemas import PhotoLink

router = APIRouter(prefix="/api", tags=["files"])


@router.post("/societies/{society_id}/files", response_model=PhotoLink, status_code=201)
async def upload_file(
    file: UploadFile,
    purpose: Literal["request"],
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PhotoLink:
    """JPEG, PNG or WebP up to 5 MB. Gate photos use POST /api/gate/visits/{id}/photo."""
    raise NotImplementedError


@router.get("/files/raw/{storage_key:path}", include_in_schema=False)
async def read_local_file(storage_key: str, expires: int, signature: str) -> Response:
    """Serves local-disk files (development and tests) for links made by file_links."""
    raise NotImplementedError
