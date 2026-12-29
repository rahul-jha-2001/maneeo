"""Turns visit rows into what the apps show, with a fixed number of queries."""

from collections.abc import Sequence
from datetime import timedelta
from typing import Any
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate.common import (
    effective_decision,
    effective_status,
    expires_at,
    flat_labels,
    user_names,
)
from src.gate.models import Gate, GateVisit, GateVisitFlat
from src.gate.schemas import VisitFlat, VisitOut
from src.properties.models import Society
from src.shared.models import utc_now
from src.shared.schemas import PhotoLink


async def photo_links(
    db: AsyncSession, society_id: UUID, file_ids: Sequence[UUID | None]
) -> dict[UUID, PhotoLink]:
    wanted = {i for i in file_ids if i is not None}
    if not wanted:
        return {}
    links = await files.file_links(db, society_id=society_id, file_ids=wanted)
    return {file_id: PhotoLink(id=file_id, url=url) for file_id, url in links.items()}


async def visit_outs(
    db: AsyncSession,
    society: Society,
    visits: Sequence[GateVisit],
    shown_flats: dict[UUID, set[UUID]] | None = None,
) -> list[VisitOut]:
    """``shown_flats`` limits each visit's flats to what a resident may see."""
    if not visits:
        return []
    rows = (
        await db.scalars(
            select(GateVisitFlat)
            .where(
                GateVisitFlat.society_id == society.id,
                GateVisitFlat.visit_id.in_([v.id for v in visits]),
            )
            .execution_options(populate_existing=True)
        )
    ).all()
    labels = await flat_labels(db, society.id, {r.flat_id for r in rows})
    order = {flat_id: position for position, flat_id in enumerate(labels)}
    names = await user_names(db, [r.decided_by_user_id for r in rows])
    found = await db.execute(select(Gate.id, Gate.name).where(Gate.society_id == society.id))
    gates = {row.id: row.name for row in found}
    photos = await photo_links(db, society.id, [v.photo_file_id for v in visits])

    by_visit: dict[UUID, list[GateVisitFlat]] = {}
    for row in sorted(rows, key=lambda r: order[r.flat_id]):
        if shown_flats is None or row.flat_id in shown_flats.get(row.visit_id, set()):
            by_visit.setdefault(row.visit_id, []).append(row)
    now = utc_now()
    wait = timedelta(seconds=society.visitor_response_seconds)
    result = []
    for visit in visits:
        values: dict[str, Any] = {
            name: getattr(visit, name)
            for name in (
                "id",
                "kind",
                "visitor_name",
                "vehicle_number",
                "company",
                "party_size",
                "arrived_at",
                "asked_at",
                "entered_at",
                "left_at",
            )
        }
        status = effective_status(visit, now)
        result.append(
            VisitOut(
                **values,
                status=status,
                expires_at=expires_at(visit),
                photo=photos.get(visit.photo_file_id) if visit.photo_file_id else None,
                gate_name=gates[visit.gate_id],
                call_from=visit.arrived_at + wait if status in ("waiting", "expired") else None,
                flats=[
                    VisitFlat.model_validate(
                        {
                            "flat_id": r.flat_id,
                            "label": labels[r.flat_id],
                            "decision": effective_decision(r, visit, now),
                            "decided_via": r.decided_via,
                            "decided_by_user_id": r.decided_by_user_id,
                            "decided_by": names.get(r.decided_by_user_id)
                            if r.decided_by_user_id
                            else None,
                            "decided_at": r.decided_at,
                            "resident_check": r.resident_check,
                        }
                    )
                    for r in by_visit.get(visit.id, [])
                ],
            )
        )
    return result
