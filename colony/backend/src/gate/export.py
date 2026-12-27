"""The register as a spreadsheet file."""

import csv
import io
from datetime import date, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.common import day_start, zone
from src.gate.models import GateVisit
from src.gate.register import arrived_between, corrections_of
from src.properties.access import Access
from src.shared.audit import record_audit
from src.shared.errors import Unprocessable

MAX_DAYS = 92
HEADINGS = [
    "Arrived",
    "Gate",
    "Kind",
    "Visitor",
    "Phone",
    "Vehicle",
    "Company",
    "People",
    "Flats",
    "Status",
    "Entered",
    "Left",
    "Guard",
    "Flags",
    "Corrections",
]


def safe_cell(value: str) -> str:
    """Stop spreadsheets reading typed text as a formula."""
    return f"'{value}" if value.startswith(("=", "+", "-", "@", "\t", "\r")) else value


async def export_csv(db: AsyncSession, access: Access, start: date, end: date) -> bytes:
    if not 0 <= (end - start).days < MAX_DAYS:
        raise Unprocessable("invalid_range", "Choose at most 92 days")
    society = access.society
    rows = await arrived_between(
        db, society, day_start(society, start), day_start(society, end + timedelta(days=1))
    )
    ids = [r.id for r in rows]
    phones = {}
    for first in range(0, len(ids), 5000):
        for visit_id, phone in await db.execute(
            select(GateVisit.id, GateVisit.visitor_phone).where(
                GateVisit.id.in_(ids[first : first + 5000])
            )
        ):
            phones[visit_id] = phone
    corrections: dict[object, list[str]] = {}
    for c in await corrections_of(db, ids):
        value = "removed" if c.new_value is None else c.new_value
        corrections.setdefault(c.visit_id, []).append(f"{c.field}: {value} ({c.reason})")

    local = zone(society)

    def when(value: datetime | None) -> str:
        return value.astimezone(local).strftime("%Y-%m-%d %H:%M") if value else ""

    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(HEADINGS)
    for r in rows:
        cells = [
            when(r.arrived_at),
            r.gate_name,
            r.kind,
            r.visitor_name or "",
            phones.get(r.id) or "",
            r.vehicle_number or "",
            r.company or "",
            str(r.party_size),
            "; ".join(f"{f.label} ({f.decision})" for f in r.flats),
            r.status,
            when(r.entered_at),
            when(r.left_at),
            r.guard_name or "",
            "; ".join(r.flags),
            "; ".join(corrections.get(r.id, [])),
        ]
        writer.writerow([safe_cell(c) for c in cells])
    record_audit(
        db,
        action="gate.register_export",
        entity_type="society",
        entity_id=society.id,
        actor_user_id=access.user.id,
        society_id=society.id,
        details={"start": start.isoformat(), "end": end.isoformat(), "rows": len(rows)},
    )
    await db.commit()
    return out.getvalue().encode("utf-8-sig")
