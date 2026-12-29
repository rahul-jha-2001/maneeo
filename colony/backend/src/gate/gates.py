"""Society gates."""

from uuid import uuid4

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate
from src.gate.schemas import GateIn, GateOut
from src.properties.access import Access
from src.shared.audit import record_audit
from src.shared.errors import Conflict


async def list_gates(db: AsyncSession, access: Access) -> list[GateOut]:
    gates = await db.scalars(
        select(Gate).where(Gate.society_id == access.society.id).order_by(Gate.name)
    )
    return [GateOut.model_validate(g) for g in gates]


async def create_gate(db: AsyncSession, access: Access, body: GateIn) -> GateOut:
    gate = Gate(id=uuid4(), society_id=access.society.id, name=body.name, is_active=True)
    db.add(gate)
    try:
        await db.flush()
    except IntegrityError as error:
        raise Conflict("gate_name_taken", "A gate with this name already exists") from error
    record_audit(
        db,
        action="gate.create",
        entity_type="gate",
        entity_id=gate.id,
        actor_user_id=access.user.id,
        society_id=access.society.id,
        details={"fields": ["name"]},
    )
    await db.commit()
    return GateOut.model_validate(gate)
