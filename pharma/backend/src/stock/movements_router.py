from datetime import date, datetime
from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, Query, status
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.premises.dependencies import PremisesContext, get_premises_context
from src.publishing.rules.registry import NoRuleError, rule_for
from src.publishing.service import refresh_live_stock
from src.shared.database import get_db_session
from src.shared.errors import Conflict
from src.shared.models import utc_now
from src.stock.ledger import MovementKind, apply_movement
from src.stock.medicines import IST, today_ist
from src.stock.models import StockMovement

movements_router = APIRouter(prefix="/api/premises/{premises_id}", tags=["stock"])


class MovementCreate(BaseModel):
    medicine_id: UUID
    kind: MovementKind
    quantity: int
    batch_no: str | None = Field(default=None, max_length=128)
    expiry_date: date | None = None
    reason: str | None = Field(default=None, max_length=500)


class MovementResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    premises_id: UUID
    medicine_id: UUID
    kind: str
    delta: int
    resulting_on_hand: int
    batch_no: str | None
    expiry_date: date | None
    import_job_id: UUID | None
    actor: str
    reason: str | None
    occurred_at: datetime


class MovementListResponse(BaseModel):
    items: list[MovementResponse]
    total: int
    limit: int
    offset: int


class StockConfirmResponse(BaseModel):
    stock_verified_at: datetime


@movements_router.post(
    "/stock-movements",
    response_model=MovementResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_stock_movement(
    body: MovementCreate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> MovementResponse:
    movement = await apply_movement(
        db,
        premises_id=ctx.premises.id,
        medicine_id=body.medicine_id,
        kind=body.kind,
        quantity=body.quantity,
        actor=ctx.actor,
        batch_no=body.batch_no,
        expiry_date=body.expiry_date,
        reason=body.reason,
    )
    await db.commit()
    await db.refresh(movement)
    return MovementResponse.model_validate(movement)


@movements_router.get("/stock-movements", response_model=MovementListResponse)
async def list_stock_movements(
    medicine_id: UUID | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> MovementListResponse:
    filters: list[Any] = [StockMovement.premises_id == ctx.premises.id]
    if medicine_id is not None:
        filters.append(StockMovement.medicine_id == medicine_id)

    total = int(
        (await db.execute(select(func.count(StockMovement.id)).where(*filters))).scalar_one()
    )
    rows = (
        (
            await db.execute(
                select(StockMovement)
                .where(*filters)
                .order_by(StockMovement.occurred_at.desc(), StockMovement.id.desc())
                .limit(limit)
                .offset(offset)
            )
        )
        .scalars()
        .all()
    )
    return MovementListResponse(
        items=[MovementResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@movements_router.post("/stock/confirm", response_model=StockConfirmResponse)
async def confirm_stock(
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> StockConfirmResponse:
    # "Stock is correct" keeps fresh stock fresh. Once stock is out of date
    # only a new stock file brings it back, so the page is not vouched for
    # on a tap alone. A first confirm (never checked) is allowed.
    verified_at = ctx.premises.stock_verified_at
    if verified_at is not None:
        today = today_ist()
        try:
            limit = rule_for(ctx.premises.jurisdiction, ctx.premises.pharmacy_type, today)
            stale_after_days = limit.stale_after_days
        except NoRuleError:
            stale_after_days = 7
        if (today - verified_at.astimezone(IST).date()).days > stale_after_days:
            raise Conflict(
                "stock_out_of_date",
                "Stock is out of date: upload this week's stock file instead",
            )
    now = utc_now()
    ctx.premises.stock_verified_at = now
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="stock.confirmed",
        entity_type="premises",
        entity_id=ctx.premises.id,
        after={"stock_verified_at": now.isoformat()},
    )
    await refresh_live_stock(db, ctx)
    await db.commit()
    return StockConfirmResponse(stock_verified_at=now)
