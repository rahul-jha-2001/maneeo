from datetime import datetime
from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, Header, Query, Response, status
from pydantic import BaseModel, ConfigDict
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.premises.dependencies import PremisesContext, get_premises_context, require_owner
from src.publishing import snapshot as snapshot_mod
from src.publishing.data import load_premises_data
from src.publishing.models import Publication
from src.publishing.readiness import evaluate
from src.publishing.rules.registry import NoRuleError, rule_for
from src.publishing.service import publish, unpublish
from src.shared.database import get_db_session
from src.shared.errors import NotFound, Unprocessable
from src.shared.models import utc_now
from src.stock.medicines import today_ist

publishing_router = APIRouter(prefix="/api/premises/{premises_id}", tags=["publishing"])


class FindingResponse(BaseModel):
    code: str
    blocking: bool
    message: str
    details: dict[str, Any]


class ReadinessResponse(BaseModel):
    rule_id: str
    findings: list[FindingResponse]
    can_publish: bool
    last_publish_error: str | None


class PreviewResponse(BaseModel):
    rule_id: str
    snapshot: dict[str, Any]
    findings: list[FindingResponse]


class PublishResponse(BaseModel):
    id: UUID
    sequence: int
    published_at: datetime


class PublicationSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    sequence: int
    rule_id: str
    stock_verified_at: datetime | None
    published_by: str
    published_at: datetime


class PublicationListResponse(BaseModel):
    items: list[PublicationSummary]
    total: int
    limit: int
    offset: int


class PublicationDetailResponse(PublicationSummary):
    snapshot: dict[str, Any]


@publishing_router.get("/readiness", response_model=ReadinessResponse)
async def get_readiness(
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> ReadinessResponse:
    data = await load_premises_data(db, ctx.premises.id)
    today = today_ist()
    try:
        rule = rule_for(data.premises.jurisdiction, data.premises.pharmacy_type, today)
    except NoRuleError as err:
        raise Unprocessable("no_disclosure_rule", str(err)) from None

    findings = evaluate(rule, data, today)
    return ReadinessResponse(
        rule_id=rule.id,
        findings=[FindingResponse(**f.to_dict()) for f in findings],
        can_publish=not any(f.blocking for f in findings),
        last_publish_error=data.last_publish_error,
    )


@publishing_router.get("/publication/preview", response_model=PreviewResponse)
async def preview_publication(
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PreviewResponse:
    data = await load_premises_data(db, ctx.premises.id)
    today = today_ist()
    try:
        rule = rule_for(data.premises.jurisdiction, data.premises.pharmacy_type, today)
    except NoRuleError as err:
        raise Unprocessable("no_disclosure_rule", str(err)) from None

    findings = evaluate(rule, data, today)
    snap = snapshot_mod.build(
        rule,
        data,
        file_url=lambda fid: f"/api/premises/{ctx.premises.id}/files/{fid}",
        now=utc_now(),
    )
    return PreviewResponse(
        rule_id=rule.id,
        snapshot=snap,
        findings=[FindingResponse(**f.to_dict()) for f in findings],
    )


@publishing_router.post(
    "/publication",
    response_model=PublishResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_publication(
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> PublishResponse:
    if not idempotency_key:
        raise Unprocessable(
            "idempotency_key_required",
            "Idempotency-Key header is required to publish",
        )
    try:
        key_uuid = UUID(idempotency_key)
    except ValueError:
        raise Unprocessable(
            "idempotency_key_required",
            "Idempotency-Key header must be a valid UUID",
        ) from None

    pub = await publish(db, ctx, key_uuid)
    return PublishResponse(id=pub.id, sequence=pub.sequence, published_at=pub.published_at)


@publishing_router.delete("/publication", status_code=status.HTTP_204_NO_CONTENT)
async def delete_publication(
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    await unpublish(db, ctx)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@publishing_router.get("/publications", response_model=PublicationListResponse)
async def list_publications(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PublicationListResponse:
    total = int(
        (
            await db.execute(
                select(func.count(Publication.id)).where(Publication.premises_id == ctx.premises.id)
            )
        ).scalar_one()
    )
    rows = (
        (
            await db.execute(
                select(Publication)
                .where(Publication.premises_id == ctx.premises.id)
                .order_by(Publication.sequence.desc())
                .limit(limit)
                .offset(offset)
            )
        )
        .scalars()
        .all()
    )
    return PublicationListResponse(
        items=[PublicationSummary.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@publishing_router.get("/publications/{publication_id}", response_model=PublicationDetailResponse)
async def get_publication(
    publication_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PublicationDetailResponse:
    pub = (
        await db.execute(
            select(Publication).where(
                Publication.id == publication_id,
                Publication.premises_id == ctx.premises.id,
            )
        )
    ).scalar_one_or_none()
    if pub is None:
        raise NotFound("publication_not_found", "Publication not found")
    return PublicationDetailResponse.model_validate(pub)
