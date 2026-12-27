from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access
from src.properties.common import audit
from src.properties.models import Society
from src.properties.schemas import SocietyPatch

_CLEARABLE = {"address", "city", "state", "pincode"}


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
