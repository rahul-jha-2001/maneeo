"""The database itself refuses to rewrite history."""

from uuid import uuid4

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate, GateEvent, GateVisit
from src.shared.models import utc_now
from tests.world import make_world


async def _visit(db: AsyncSession) -> None:
    world = await make_world(db)
    gate = Gate(id=uuid4(), society_id=world.society_id, name="Main")
    db.add(gate)
    await db.flush()
    visit = GateVisit(
        id=uuid4(),
        society_id=world.society_id,
        gate_id=gate.id,
        kind="guest",
        visitor_name="Amit",
        status="waiting",
        arrived_at=utc_now(),
        asked_at=utc_now(),
    )
    db.add(visit)
    await db.flush()
    db.add(
        GateEvent(
            society_id=world.society_id, visit_id=visit.id, kind="arrived", occurred_at=utc_now()
        )
    )
    await db.commit()


@pytest.mark.parametrize(
    "statement",
    [
        "UPDATE colony.gate_events SET kind = 'left'",
        "DELETE FROM colony.gate_events",
        "DELETE FROM colony.gate_visits",
        "UPDATE colony.gate_visits SET visitor_name = 'Someone else'",
        "UPDATE colony.gate_visits SET visitor_name = NULL",
        "UPDATE colony.gate_visits SET arrived_at = now() - interval '1 day'",
        "UPDATE colony.gate_visits SET party_size = 4",
    ],
)
async def test_history_cannot_be_rewritten(db: AsyncSession, statement: str) -> None:
    await _visit(db)
    with pytest.raises(DBAPIError):
        await db.execute(text(statement))


async def test_status_moves_and_details_are_removed_once(db: AsyncSession) -> None:
    await _visit(db)
    await db.execute(text("UPDATE colony.gate_visits SET status = 'inside', entered_at = now()"))
    await db.execute(text("UPDATE colony.gate_visits SET visitor_name = NULL, purged_at = now()"))
    with pytest.raises(DBAPIError):
        await db.execute(text("UPDATE colony.gate_visits SET visitor_name = 'Back again'"))
