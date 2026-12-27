"""Removes visitors' personal details once a society no longer keeps them."""

from uuid import UUID

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate.models import GateCorrection, GateEvent, GateVisit, VisitorPass
from src.properties.models import Society
from src.shared.jobs import periodic
from src.shared.models import utc_now

BATCH = 500


@periodic("gate_retention", every_seconds=3600)
async def purge_old_visits(db: AsyncSession) -> None:
    while await _purge_batch(db) == BATCH:
        pass
    # Passes keep their dates and counts, but not the guest's name.
    await db.execute(
        update(VisitorPass)
        .where(
            VisitorPass.society_id == Society.id,
            VisitorPass.visitor_name.is_not(None),
            VisitorPass.valid_until
            < func.now() - func.make_interval(0, 0, 0, Society.gate_retention_days),
        )
        .values(visitor_name=None)
    )
    await db.commit()


async def _purge_batch(db: AsyncSession) -> int:
    kept_for = func.make_interval(0, 0, 0, Society.gate_retention_days)
    visits = (
        await db.scalars(
            select(GateVisit)
            .join(Society, Society.id == GateVisit.society_id)
            .where(GateVisit.purged_at.is_(None), GateVisit.arrived_at < func.now() - kept_for)
            .order_by(GateVisit.arrived_at)
            .limit(BATCH)
            .with_for_update(of=GateVisit, skip_locked=True)
        )
    ).all()
    if not visits:
        return 0
    now = utc_now()
    photos: dict[UUID, list[UUID]] = {}
    for visit in visits:
        if visit.photo_file_id is not None:
            photos.setdefault(visit.society_id, []).append(visit.photo_file_id)
        visit.visitor_name = visit.visitor_phone = None
        visit.vehicle_number = visit.company = None
        visit.photo_file_id = None
        visit.purged_at = now
        db.add(
            GateEvent(
                society_id=visit.society_id, visit_id=visit.id, kind="purged", occurred_at=now
            )
        )
    await db.execute(
        update(GateCorrection)
        .where(GateCorrection.visit_id.in_([v.id for v in visits]))
        .values(new_value=None)
    )
    await db.flush()
    for society_id, file_ids in photos.items():
        await files.delete_files(db, society_id=society_id, file_ids=file_ids)
    await db.commit()
    return len(visits)
