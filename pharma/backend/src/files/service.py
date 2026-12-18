import hashlib
import io
from typing import Literal
from uuid import UUID

from PIL import Image, ImageOps, UnidentifiedImageError
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import undefer

from src.files.models import StoredFile
from src.shared.config import get_settings
from src.shared.errors import NotFound, PayloadTooLarge, UnsupportedMediaType

Purpose = Literal["pharmacist_photo", "licence_document", "price_list", "stock_import"]

_JPEG_MAGIC = b"\xff\xd8\xff"
_PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
_PDF_MAGIC = b"%PDF-"
_ZIP_MAGIC = b"PK\x03\x04"

_MAX_IMAGE_SIDE = 1600
_JPEG_QUALITY = 85


def _is_jpeg(data: bytes) -> bool:
    return data.startswith(_JPEG_MAGIC)


def _is_png(data: bytes) -> bool:
    return data.startswith(_PNG_MAGIC)


def _is_webp(data: bytes) -> bool:
    return len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP"


def _is_pdf(data: bytes) -> bool:
    return data.startswith(_PDF_MAGIC)


def _is_xlsx(data: bytes) -> bool:
    return data.startswith(_ZIP_MAGIC)


def _is_utf8_csv(data: bytes) -> bool:
    if not data or b"\x00" in data:
        return False
    try:
        data.decode("utf-8-sig")
    except UnicodeDecodeError:
        return False
    return True


def _reencode_image_to_jpeg(data: bytes) -> bytes:
    try:
        with Image.open(io.BytesIO(data)) as raw_img:
            img = ImageOps.exif_transpose(raw_img)
            if img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info):
                rgba = img.convert("RGBA")
                background = Image.new("RGB", rgba.size, (255, 255, 255))
                background.paste(rgba, mask=rgba.split()[-1])
                rgb = background
            else:
                rgb = img.convert("RGB")

            if max(rgb.size) > _MAX_IMAGE_SIDE:
                rgb.thumbnail((_MAX_IMAGE_SIDE, _MAX_IMAGE_SIDE), Image.Resampling.LANCZOS)

            out = io.BytesIO()
            rgb.save(out, format="JPEG", quality=_JPEG_QUALITY, optimize=True)
            return out.getvalue()
    except (UnidentifiedImageError, OSError, ValueError):
        raise UnsupportedMediaType(
            "unsupported_file_type",
            "Uploaded file is not a valid image",
        ) from None


def _process_upload(purpose: Purpose, data: bytes) -> tuple[bytes, str]:
    settings = get_settings()
    if len(data) > settings.MAX_UPLOAD_BYTES:
        raise PayloadTooLarge(
            "file_too_large",
            f"File exceeds maximum allowed size of {settings.MAX_UPLOAD_BYTES} bytes",
        )
    if not data:
        raise UnsupportedMediaType("unsupported_file_type", "Empty file is not allowed")

    if purpose == "pharmacist_photo":
        if _is_jpeg(data) or _is_png(data) or _is_webp(data):
            return _reencode_image_to_jpeg(data), "image/jpeg"
        raise UnsupportedMediaType(
            "unsupported_file_type",
            "Pharmacist photos must be JPEG, PNG, or WebP",
        )

    if purpose in ("licence_document", "price_list"):
        if _is_pdf(data):
            return data, "application/pdf"
        if _is_jpeg(data) or _is_png(data):
            return _reencode_image_to_jpeg(data), "image/jpeg"
        raise UnsupportedMediaType(
            "unsupported_file_type",
            "Documents and price lists must be PDF, JPEG, or PNG",
        )

    if purpose == "stock_import":
        if _is_xlsx(data):
            return (
                data,
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            )
        if _is_utf8_csv(data):
            return data, "text/csv"
        raise UnsupportedMediaType(
            "unsupported_file_type",
            "Stock imports must be XLSX or UTF-8 CSV",
        )

    raise UnsupportedMediaType("unsupported_file_type", "Unsupported file purpose")


async def store_upload(
    db: AsyncSession,
    *,
    premises_id: UUID,
    purpose: Purpose,
    data: bytes,
) -> StoredFile:
    processed, content_type = _process_upload(purpose, data)
    digest = hashlib.sha256(processed).hexdigest()
    stored = StoredFile(
        premises_id=premises_id,
        purpose=purpose,
        content_type=content_type,
        size_bytes=len(processed),
        sha256=digest,
        content=processed,
        is_public=False,
        publication_id=None,
    )
    db.add(stored)
    await db.flush()
    return stored


async def get_private_file(
    db: AsyncSession,
    premises_id: UUID,
    file_id: UUID,
    *,
    load_content: bool = False,
) -> StoredFile:
    stmt = select(StoredFile).where(
        StoredFile.id == file_id,
        StoredFile.premises_id == premises_id,
        StoredFile.is_public.is_(False),
    )
    if load_content:
        stmt = stmt.options(undefer(StoredFile.content))
    stored = (await db.execute(stmt)).scalar_one_or_none()
    if stored is None:
        raise NotFound("file_not_found", "File not found")
    return stored


async def make_public_copy(
    db: AsyncSession,
    file: StoredFile,
    publication_id: UUID,
) -> StoredFile:
    loaded = (
        await db.execute(
            select(StoredFile).options(undefer(StoredFile.content)).where(StoredFile.id == file.id)
        )
    ).scalar_one()
    content = loaded.content
    content_type = loaded.content_type
    if content_type.startswith("image/"):
        content = _reencode_image_to_jpeg(content)
        content_type = "image/jpeg"
    copy = StoredFile(
        premises_id=loaded.premises_id,
        purpose=loaded.purpose,
        content_type=content_type,
        size_bytes=len(content),
        sha256=hashlib.sha256(content).hexdigest(),
        content=content,
        is_public=True,
        publication_id=publication_id,
    )
    db.add(copy)
    await db.flush()
    return copy
