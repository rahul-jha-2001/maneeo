from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, Response, UploadFile, status
from pydantic import BaseModel, ConfigDict
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.files.service import Purpose, get_private_file, store_upload
from src.premises.dependencies import PremisesContext, get_premises_context
from src.shared.config import get_settings
from src.shared.database import get_db_session
from src.shared.errors import PayloadTooLarge

files_router = APIRouter(prefix="/api/premises/{premises_id}/files", tags=["files"])


class FileUploadResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    purpose: str
    content_type: str
    size_bytes: int


@files_router.post("", response_model=FileUploadResponse, status_code=status.HTTP_201_CREATED)
async def upload_file(
    purpose: Purpose = Form(...),
    file: UploadFile = File(...),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> FileUploadResponse:
    max_bytes = get_settings().MAX_UPLOAD_BYTES
    data = await file.read(max_bytes + 1)
    if len(data) > max_bytes:
        raise PayloadTooLarge(
            "file_too_large",
            f"File exceeds maximum allowed size of {max_bytes} bytes",
        )
    stored = await store_upload(db, premises_id=ctx.premises.id, purpose=purpose, data=data)
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="file.uploaded",
        entity_type="file",
        entity_id=stored.id,
        after={
            "purpose": stored.purpose,
            "content_type": stored.content_type,
            "size_bytes": stored.size_bytes,
            "sha256": stored.sha256,
        },
    )
    await db.commit()
    return FileUploadResponse.model_validate(stored)


@files_router.get("/{file_id}")
async def download_file(
    file_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    stored = await get_private_file(db, ctx.premises.id, file_id, load_content=True)
    return Response(content=stored.content, media_type=stored.content_type)
