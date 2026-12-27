from typing import Any
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.models import AuditEvent


def record_audit(
    db: AsyncSession,
    *,
    action: str,
    entity_type: str,
    entity_id: UUID | None,
    actor_user_id: UUID | None,
    society_id: UUID,
    details: dict[str, Any] | None = None,
) -> None:
    """Add an audit event to the current transaction. Never put phone numbers in details."""
    db.add(
        AuditEvent(
            society_id=society_id,
            actor_user_id=actor_user_id,
            action=action,
            entity_type=entity_type,
            entity_id=entity_id,
            details=details or {},
        )
    )
