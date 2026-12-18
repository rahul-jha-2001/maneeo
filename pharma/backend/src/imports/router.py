import csv
import io
import json
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, Response, UploadFile, status
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.files.service import store_upload
from src.imports.mapping import TARGETS, find_header
from src.imports.models import ImportJob
from src.imports.parse import read_table
from src.imports.service import apply_import
from src.imports.validate import validate_rows
from src.premises.dependencies import PremisesContext, get_premises_context
from src.shared.config import get_settings
from src.shared.database import get_db_session
from src.shared.errors import NotFound, PayloadTooLarge, Unprocessable
from src.stock.models import Medicine

imports_router = APIRouter(prefix="/api/premises/{premises_id}/imports", tags=["imports"])

ImportMode = Literal["incremental", "full_replace"]


class ImportErrorItem(BaseModel):
    row: int
    column: str
    message: str


class ImportPreviewResponse(BaseModel):
    job_id: UUID
    mode: str
    row_count: int
    new_medicines: int
    updated_medicines: int
    error_count: int
    errors: list[ImportErrorItem]
    mapping: dict[str, int]
    duplicate_of_job_id: UUID | None
    unlisted_count: int
    sample_rows: list[dict[str, Any]]


class ImportJobResponse(BaseModel):
    id: UUID
    mode: str
    status: str
    row_count: int
    error_count: int
    errors: list[ImportErrorItem]
    mapping: dict[str, int]
    duplicate_of_job_id: UUID | None
    result: dict[str, int] | None
    applied_at: datetime | None
    created_at: datetime
    # Present while the job awaits confirmation, counted against current stock.
    # None once applied: then `result` is the record of what happened.
    new_medicines: int | None
    updated_medicines: int | None
    unlisted_count: int | None
    sample_rows: list[dict[str, Any]]


class ImportConfirmRequest(BaseModel):
    zero_unlisted: bool = False
    allow_duplicate: bool = False


class ImportResultResponse(BaseModel):
    created: int
    updated: int
    movements: int
    zeroed: int


def _parse_mapping_override(raw: str | None) -> dict[str, int] | None:
    if raw is None or not raw.strip():
        return None
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError:
        raise Unprocessable("invalid_mapping", "Mapping must be valid JSON") from None
    if not isinstance(parsed, dict):
        raise Unprocessable("invalid_mapping", "Mapping must be a JSON object")
    valid_targets = set(TARGETS)
    out: dict[str, int] = {}
    for k, v in parsed.items():
        if k not in valid_targets or not isinstance(v, int) or v < 0:
            raise Unprocessable("invalid_mapping", f"Invalid mapping entry: {k!r}: {v!r}")
        out[k] = v
    return out


SAMPLE_ROW_COUNT = 10


@dataclass(frozen=True)
class PreviewCounts:
    new_medicines: int
    updated_medicines: int
    unlisted_count: int


async def _preview_counts(
    db: AsyncSession, premises_id: UUID, mode: str, imported_keys: set[str]
) -> PreviewCounts:
    existing_meds = (
        (await db.execute(select(Medicine).where(Medicine.premises_id == premises_id)))
        .scalars()
        .all()
    )
    existing_keys = {m.name_key for m in existing_meds}
    unlisted = 0
    if mode == "full_replace":
        unlisted = sum(
            1
            for m in existing_meds
            if m.is_active and m.on_hand is not None and m.name_key not in imported_keys
        )
    return PreviewCounts(
        new_medicines=sum(1 for k in imported_keys if k not in existing_keys),
        updated_medicines=sum(1 for k in imported_keys if k in existing_keys),
        unlisted_count=unlisted,
    )


def _sample_rows(parsed_rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return [
        {k: v for k, v in row.items() if k != "name_key"} for row in parsed_rows[:SAMPLE_ROW_COUNT]
    ]


@imports_router.post("", response_model=ImportPreviewResponse, status_code=status.HTTP_201_CREATED)
async def create_import(
    mode: ImportMode = Form(...),
    mapping: str | None = Form(default=None),
    file: UploadFile = File(...),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> ImportPreviewResponse:
    settings = get_settings()
    data = await file.read(settings.MAX_UPLOAD_BYTES + 1)
    if len(data) > settings.MAX_UPLOAD_BYTES:
        raise PayloadTooLarge(
            "file_too_large",
            f"File exceeds maximum allowed size of {settings.MAX_UPLOAD_BYTES} bytes",
        )

    stored = await store_upload(db, premises_id=ctx.premises.id, purpose="stock_import", data=data)
    rows = read_table(data, stored.content_type)
    override = _parse_mapping_override(mapping)
    if override is not None:
        try:
            header_idx, _ = find_header(rows)
        except Unprocessable:
            header_idx = 0
        col_mapping = override
    else:
        header_idx, col_mapping = find_header(rows)

    data_rows = rows[header_idx + 1 :]
    if len(data_rows) > settings.IMPORT_MAX_ROWS:
        raise Unprocessable(
            "too_many_rows",
            f"File exceeds the maximum of {settings.IMPORT_MAX_ROWS} rows",
        )

    validation = validate_rows(rows, header_idx, col_mapping)
    if validation.data_row_count > settings.IMPORT_MAX_ROWS:
        raise Unprocessable(
            "too_many_rows",
            f"File exceeds the maximum of {settings.IMPORT_MAX_ROWS} rows",
        )

    imported_keys = {item.name_key for item in validation.items}
    counts = await _preview_counts(db, ctx.premises.id, mode, imported_keys)

    dup_job_id = (
        await db.execute(
            select(ImportJob.id)
            .where(
                ImportJob.premises_id == ctx.premises.id,
                ImportJob.file_sha256 == stored.sha256,
                ImportJob.status == "applied",
            )
            .order_by(ImportJob.applied_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()

    error_dicts = [e.to_dict() for e in validation.errors]
    parsed_dicts = [item.to_dict() for item in validation.items]

    job = ImportJob(
        premises_id=ctx.premises.id,
        file_id=stored.id,
        file_sha256=stored.sha256,
        mode=mode,
        column_mapping=col_mapping,
        status="previewed",
        row_count=validation.data_row_count,
        error_rows=error_dicts,
        parsed_rows=parsed_dicts,
        duplicate_of_job_id=dup_job_id,
        result=None,
        applied_at=None,
        actor=ctx.actor,
    )
    db.add(job)
    await db.flush()

    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="import.previewed",
        entity_type="import_job",
        entity_id=job.id,
        after={
            "mode": mode,
            "row_count": validation.data_row_count,
            "error_count": len(error_dicts),
            "duplicate_of_job_id": str(dup_job_id) if dup_job_id else None,
        },
    )
    await db.commit()

    return ImportPreviewResponse(
        job_id=job.id,
        mode=job.mode,
        row_count=job.row_count,
        new_medicines=counts.new_medicines,
        updated_medicines=counts.updated_medicines,
        error_count=len(error_dicts),
        errors=[ImportErrorItem(**e) for e in error_dicts[:50]],
        mapping=col_mapping,
        duplicate_of_job_id=dup_job_id,
        unlisted_count=counts.unlisted_count,
        sample_rows=_sample_rows(parsed_dicts),
    )


async def _load_job(db: AsyncSession, premises_id: UUID, job_id: UUID) -> ImportJob:
    job = (
        await db.execute(
            select(ImportJob).where(
                ImportJob.id == job_id,
                ImportJob.premises_id == premises_id,
            )
        )
    ).scalar_one_or_none()
    if job is None:
        raise NotFound("import_job_not_found", "Import job not found")
    return job


@imports_router.get("/{job_id}", response_model=ImportJobResponse)
async def get_import_job(
    job_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> ImportJobResponse:
    job = await _load_job(db, ctx.premises.id, job_id)
    counts: PreviewCounts | None = None
    if job.status == "previewed":
        imported_keys = {str(row["name_key"]) for row in job.parsed_rows}
        counts = await _preview_counts(db, ctx.premises.id, job.mode, imported_keys)
    return ImportJobResponse(
        id=job.id,
        mode=job.mode,
        status=job.status,
        row_count=job.row_count,
        error_count=len(job.error_rows),
        errors=[ImportErrorItem(**e) for e in job.error_rows[:50]],
        mapping=job.column_mapping,
        duplicate_of_job_id=job.duplicate_of_job_id,
        result=job.result,
        applied_at=job.applied_at,
        created_at=job.created_at,
        new_medicines=counts.new_medicines if counts else None,
        updated_medicines=counts.updated_medicines if counts else None,
        unlisted_count=counts.unlisted_count if counts else None,
        sample_rows=_sample_rows(job.parsed_rows),
    )


@imports_router.get("/{job_id}/errors.csv")
async def download_import_errors(
    job_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    job = await _load_job(db, ctx.premises.id, job_id)
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["row", "column", "message"])
    for err in job.error_rows:
        err_dict: dict[str, Any] = err
        writer.writerow(
            [err_dict.get("row", ""), err_dict.get("column", ""), err_dict.get("message", "")]
        )
    return Response(content=buf.getvalue(), media_type="text/csv")


@imports_router.post("/{job_id}/confirm", response_model=ImportResultResponse)
async def confirm_import(
    job_id: UUID,
    body: ImportConfirmRequest,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> ImportResultResponse:
    job = await _load_job(db, ctx.premises.id, job_id)
    result = await apply_import(
        db,
        ctx,
        job,
        zero_unlisted=body.zero_unlisted,
        allow_duplicate=body.allow_duplicate,
    )
    return ImportResultResponse(
        created=result.created,
        updated=result.updated,
        movements=result.movements,
        zeroed=result.zeroed,
    )
