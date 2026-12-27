from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate
from src.properties.access import Access
from src.properties.common import audit, society_today
from src.properties.models import Society, SocietyCounter, SocietyRole
from src.properties.people import find_or_add
from src.properties.schemas import SocietyPatch
from src.requests.models import ServiceCategory
from src.shared.audit import record_audit

CATEGORY_HOURS = {
    "Plumbing": 24,
    "Electrical": 24,
    "Carpentry": 72,
    "Cleaning": 24,
    "Lift": 12,
    "Security": 12,
    "Other": 48,
}
_CLEARABLE = {"address", "city", "state", "pincode"}


async def create_society(db: AsyncSession, *, name: str, admin_name: str, admin_phone: str) -> UUID:
    """An operator starts every society, with its first main admin."""
    admin = await find_or_add(db, admin_name, admin_phone)
    society = Society(name=name)
    db.add(society)
    await db.flush()
    db.add_all(
        SocietyCounter(society_id=society.id, name=n) for n in ("request", "bill", "receipt")
    )
    db.add(Gate(society_id=society.id, name="Main Gate"))
    db.add_all(
        ServiceCategory(society_id=society.id, name=category, target_hours=hours)
        for category, hours in CATEGORY_HOURS.items()
    )
    db.add(
        SocietyRole(
            society_id=society.id,
            user_id=admin.id,
            role="admin",
            starts_on=society_today(society),
        )
    )
    record_audit(
        db,
        action="society.created",
        entity_type="society",
        entity_id=society.id,
        actor_user_id=None,
        society_id=society.id,
        details={"admin_user_id": str(admin.id)},
    )
    return society.id


def update_society(db: AsyncSession, access: Access, body: SocietyPatch) -> Society:
    changes = {
        key: value
        for key, value in body.model_dump(exclude_unset=True).items()
        if value is not None or key in _CLEARABLE
    }
    for key, value in changes.items():
        setattr(access.society, key, value)
    if changes:
        audit(db, access, "society.updated", "society", access.society.id, fields=sorted(changes))
    return access.society
