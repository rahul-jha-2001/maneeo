from datetime import date
from typing import Literal
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.shared.errors import Conflict, NotFound, Unprocessable
from src.stock.models import Medicine, StockMovement

MovementKind = Literal["opening", "receipt", "issue", "adjustment", "count"]


async def apply_movement(
    db: AsyncSession,
    *,
    premises_id: UUID,
    medicine_id: UUID,
    kind: MovementKind,
    quantity: int,
    actor: str,
    batch_no: str | None = None,
    expiry_date: date | None = None,
    reason: str | None = None,
    import_job_id: UUID | None = None,
) -> StockMovement:
    med = (
        await db.execute(
            select(Medicine)
            .where(
                Medicine.id == medicine_id,
                Medicine.premises_id == premises_id,
            )
            .with_for_update()
        )
    ).scalar_one_or_none()
    if med is None:
        raise NotFound("medicine_not_found", "Medicine not found")

    if kind == "opening":
        if quantity < 0:
            raise Unprocessable("invalid_quantity", "Opening quantity must be >= 0")
        if med.on_hand is not None:
            raise Conflict("opening_exists", "Opening stock is already set for this medicine")
        new_on_hand = quantity
        delta = quantity
    elif kind == "count":
        if quantity < 0:
            raise Unprocessable("invalid_quantity", "Count quantity must be >= 0")
        old = med.on_hand if med.on_hand is not None else 0
        new_on_hand = quantity
        delta = quantity - old
    elif kind == "receipt":
        if quantity <= 0:
            raise Unprocessable("invalid_quantity", "Receipt quantity must be > 0")
        if med.on_hand is None:
            raise Conflict("stock_unknown", "Opening stock must be set before receipts")
        delta = quantity
        new_on_hand = med.on_hand + delta
    elif kind == "issue":
        if quantity <= 0:
            raise Unprocessable("invalid_quantity", "Issue quantity must be > 0")
        if med.on_hand is None:
            raise Conflict("stock_unknown", "Opening stock must be set before issues")
        delta = -quantity
        new_on_hand = med.on_hand + delta
    elif kind == "adjustment":
        if quantity == 0:
            raise Unprocessable("invalid_quantity", "Adjustment quantity cannot be 0")
        if med.on_hand is None:
            raise Conflict("stock_unknown", "Opening stock must be set before adjustments")
        delta = quantity
        new_on_hand = med.on_hand + delta
    else:
        raise Unprocessable("invalid_kind", f"Unknown movement kind: {kind}")

    if new_on_hand < 0:
        raise Conflict("insufficient_stock", "Stock cannot go below zero")

    med.on_hand = new_on_hand
    movement = StockMovement(
        premises_id=premises_id,
        medicine_id=medicine_id,
        kind=kind,
        delta=delta,
        resulting_on_hand=new_on_hand,
        batch_no=batch_no.strip() if batch_no and batch_no.strip() else None,
        expiry_date=expiry_date,
        import_job_id=import_job_id,
        actor=actor,
        reason=reason.strip() if reason and reason.strip() else None,
    )
    db.add(movement)
    await db.flush()

    record_audit(
        db,
        premises_id=premises_id,
        actor=actor,
        action="stock.movement_recorded",
        entity_type="stock_movement",
        entity_id=movement.id,
        after={
            "medicine_id": str(medicine_id),
            "kind": kind,
            "delta": delta,
            "resulting_on_hand": new_on_hand,
            "import_job_id": str(import_job_id) if import_job_id else None,
        },
    )
    return movement
