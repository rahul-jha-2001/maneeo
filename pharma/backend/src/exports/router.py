import csv
import io
from typing import Any

from fastapi import APIRouter, Depends, Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.models import AuditEvent
from src.premises.dependencies import PremisesContext, require_owner
from src.publishing.models import Publication
from src.shared.database import get_db_session
from src.stock.models import Medicine, StockMovement

exports_router = APIRouter(prefix="/api/premises/{premises_id}/export", tags=["exports"])


@exports_router.get("/medicines.csv")
async def export_medicines_csv(
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    meds = (
        (
            await db.execute(
                select(Medicine)
                .where(Medicine.premises_id == ctx.premises.id)
                .order_by(Medicine.brand_name.asc(), Medicine.id.asc())
            )
        )
        .scalars()
        .all()
    )
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        [
            "id",
            "brand_name",
            "generic_name",
            "strength",
            "dosage_form",
            "manufacturer",
            "pack_size",
            "unit",
            "barcode",
            "on_hand",
            "mrp_paise",
            "sale_price_paise",
            "ptr_paise",
            "ptc_paise",
            "purchase_cost_paise",
            "price_effective_from",
            "price_source",
            "is_active",
            "created_at",
            "updated_at",
        ]
    )
    for m in meds:
        writer.writerow(
            [
                str(m.id),
                m.brand_name,
                m.generic_name or "",
                m.strength or "",
                m.dosage_form or "",
                m.manufacturer or "",
                m.pack_size or "",
                m.unit or "",
                m.barcode or "",
                "" if m.on_hand is None else m.on_hand,
                "" if m.mrp_paise is None else m.mrp_paise,
                "" if m.sale_price_paise is None else m.sale_price_paise,
                "" if m.ptr_paise is None else m.ptr_paise,
                "" if m.ptc_paise is None else m.ptc_paise,
                "" if m.purchase_cost_paise is None else m.purchase_cost_paise,
                m.price_effective_from.isoformat() if m.price_effective_from else "",
                m.price_source or "",
                "true" if m.is_active else "false",
                m.created_at.isoformat(),
                m.updated_at.isoformat(),
            ]
        )
    return Response(
        content=buf.getvalue(),
        media_type="text/csv",
        headers={"Content-Disposition": 'attachment; filename="medicines.csv"'},
    )


@exports_router.get("/movements.csv")
async def export_movements_csv(
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    moves = (
        (
            await db.execute(
                select(StockMovement)
                .where(StockMovement.premises_id == ctx.premises.id)
                .order_by(StockMovement.occurred_at.asc(), StockMovement.id.asc())
            )
        )
        .scalars()
        .all()
    )
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        [
            "id",
            "medicine_id",
            "kind",
            "delta",
            "resulting_on_hand",
            "batch_no",
            "expiry_date",
            "import_job_id",
            "actor",
            "reason",
            "occurred_at",
        ]
    )
    for mv in moves:
        writer.writerow(
            [
                str(mv.id),
                str(mv.medicine_id),
                mv.kind,
                mv.delta,
                mv.resulting_on_hand,
                mv.batch_no or "",
                mv.expiry_date.isoformat() if mv.expiry_date else "",
                str(mv.import_job_id) if mv.import_job_id else "",
                mv.actor,
                mv.reason or "",
                mv.occurred_at.isoformat(),
            ]
        )
    return Response(
        content=buf.getvalue(),
        media_type="text/csv",
        headers={"Content-Disposition": 'attachment; filename="movements.csv"'},
    )


@exports_router.get("/publications.json")
async def export_publications_json(
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> list[dict[str, Any]]:
    pubs = (
        (
            await db.execute(
                select(Publication)
                .where(Publication.premises_id == ctx.premises.id)
                .order_by(Publication.sequence.asc())
            )
        )
        .scalars()
        .all()
    )
    return [
        {
            "id": str(p.id),
            "premises_id": str(p.premises_id),
            "sequence": p.sequence,
            "rule_id": p.rule_id,
            "stock_verified_at": p.stock_verified_at.isoformat() if p.stock_verified_at else None,
            "published_by": p.published_by,
            "published_at": p.published_at.isoformat(),
            "snapshot": p.snapshot,
        }
        for p in pubs
    ]


@exports_router.get("/audit.json")
async def export_audit_json(
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> list[dict[str, Any]]:
    events = (
        (
            await db.execute(
                select(AuditEvent)
                .where(AuditEvent.premises_id == ctx.premises.id)
                .order_by(AuditEvent.at.asc(), AuditEvent.id.asc())
            )
        )
        .scalars()
        .all()
    )
    return [
        {
            "id": str(ev.id),
            "premises_id": str(ev.premises_id),
            "actor": ev.actor,
            "action": ev.action,
            "entity_type": ev.entity_type,
            "entity_id": str(ev.entity_id) if ev.entity_id else None,
            "before": ev.before,
            "after": ev.after,
            "at": ev.at.isoformat(),
        }
        for ev in events
    ]
