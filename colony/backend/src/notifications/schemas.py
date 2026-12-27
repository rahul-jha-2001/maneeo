from datetime import datetime
from typing import Any
from uuid import UUID

from src.shared.schemas import ApiOut


class NotificationOut(ApiOut):
    id: UUID
    society_id: UUID
    kind: str
    title: str
    body: str
    link: dict[str, Any]
    created_at: datetime
    read_at: datetime | None


class UnreadCount(ApiOut):
    unread: int
