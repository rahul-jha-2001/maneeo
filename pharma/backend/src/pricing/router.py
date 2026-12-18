from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.files.service import get_private_file
from src.premises.dependencies import PremisesContext, get_premises_context
from src.pricing.models import PriceList
from src.pricing.schemas import (
    PriceListCreate,
    PriceListListResponse,
    PriceListResponse,
    PriceListUpdate,
)
from src.shared.database import get_db_session
from src.shared.errors import NotFound, Unprocessable

price_lists_router = APIRouter(
    prefix="/api/premises/{premises_id}/price-lists",
    tags=["price-lists"],
)


async def _ensure_price_list_file(db: AsyncSession, premises_id: UUID, file_id: UUID) -> None:
    stored = await get_private_file(db, premises_id, file_id)
    if stored.purpose != "price_list":
        raise Unprocessable(
            "wrong_file_purpose",
            f"Expected a file with purpose 'price_list', got '{stored.purpose}'",
        )


def _pl_audit(pl: PriceList) -> dict[str, Any]:
    return {
        "manufacturer": pl.manufacturer,
        "title": pl.title,
        "version_label": pl.version_label,
        "effective_from": pl.effective_from.isoformat() if pl.effective_from else None,
        "file_id": str(pl.file_id),
        "is_public": pl.is_public,
    }


@price_lists_router.get("", response_model=PriceListListResponse)
async def list_price_lists(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PriceListListResponse:
    total = int(
        (
            await db.execute(
                select(func.count(PriceList.id)).where(PriceList.premises_id == ctx.premises.id)
            )
        ).scalar_one()
    )
    rows = (
        (
            await db.execute(
                select(PriceList)
                .where(PriceList.premises_id == ctx.premises.id)
                .order_by(PriceList.effective_from.desc().nullslast(), PriceList.created_at.desc())
                .limit(limit)
                .offset(offset)
            )
        )
        .scalars()
        .all()
    )
    return PriceListListResponse(
        items=[PriceListResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@price_lists_router.post("", response_model=PriceListResponse, status_code=status.HTTP_201_CREATED)
async def create_price_list(
    body: PriceListCreate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PriceList:
    await _ensure_price_list_file(db, ctx.premises.id, body.file_id)
    pl = PriceList(
        premises_id=ctx.premises.id,
        manufacturer=body.manufacturer.strip(),
        title=body.title.strip(),
        version_label=body.version_label.strip() if body.version_label else None,
        effective_from=body.effective_from,
        file_id=body.file_id,
        is_public=body.is_public,
    )
    db.add(pl)
    await db.flush()
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="price_list.created",
        entity_type="price_list",
        entity_id=pl.id,
        after=_pl_audit(pl),
    )
    await db.commit()
    await db.refresh(pl)
    return pl


@price_lists_router.get("/{price_list_id}", response_model=PriceListResponse)
async def get_price_list(
    price_list_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PriceList:
    pl = (
        await db.execute(
            select(PriceList).where(
                PriceList.id == price_list_id,
                PriceList.premises_id == ctx.premises.id,
            )
        )
    ).scalar_one_or_none()
    if pl is None:
        raise NotFound("price_list_not_found", "Price list not found")
    return pl


@price_lists_router.patch("/{price_list_id}", response_model=PriceListResponse)
async def update_price_list(
    price_list_id: UUID,
    body: PriceListUpdate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PriceList:
    pl = await get_price_list(price_list_id, ctx, db)
    before = _pl_audit(pl)
    updates = body.model_dump(exclude_unset=True)
    if "file_id" in updates and updates["file_id"] is not None:
        await _ensure_price_list_file(db, ctx.premises.id, updates["file_id"])
    for field, value in updates.items():
        if field in ("manufacturer", "title", "version_label") and isinstance(value, str):
            value = value.strip() or None if field == "version_label" else value.strip()
        setattr(pl, field, value)
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="price_list.updated",
        entity_type="price_list",
        entity_id=pl.id,
        before=before,
        after=_pl_audit(pl),
    )
    await db.commit()
    await db.refresh(pl)
    return pl


@price_lists_router.delete("/{price_list_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_price_list(
    price_list_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    pl = await get_price_list(price_list_id, ctx, db)
    before = _pl_audit(pl)
    await db.delete(pl)
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="price_list.deleted",
        entity_type="price_list",
        entity_id=price_list_id,
        before=before,
    )
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
