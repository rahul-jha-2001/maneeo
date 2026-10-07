import uuid
from typing import Annotated

from fastapi import Depends, Header
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import DeviceSession, User
from src.shared.database import get_db_session
from src.shared.errors import UnauthorizedException
from src.shared.models import utc_now
from src.shared.security import decode_access_token


class AuthenticatedContext:
    def __init__(self, user: User, session: DeviceSession) -> None:
        self.user = user
        self.session = session
        self.user_id = user.id
        self.session_id = session.id


async def get_current_auth(
    authorization: Annotated[str | None, Header()] = None,
    db: AsyncSession = Depends(get_db_session),
) -> AuthenticatedContext:
    if not authorization or not authorization.startswith("Bearer "):
        raise UnauthorizedException("Missing or invalid Authorization header")

    token = authorization.split(" ", 1)[1].strip()
    payload = decode_access_token(token)

    user_id_str = payload.get("sub")
    session_id_str = payload.get("sid")
    if not user_id_str or not session_id_str:
        raise UnauthorizedException("Invalid token claims")

    try:
        user_id = uuid.UUID(user_id_str)
        session_id = uuid.UUID(session_id_str)
    except ValueError:
        raise UnauthorizedException("Malformed token subject or session ID") from None

    session = await db.get(DeviceSession, session_id)
    if not session or session.revoked_at is not None or session.expires_at < utc_now():
        raise UnauthorizedException("Session has been revoked or expired")

    user = await db.get(User, user_id)
    if not user or not user.is_active:
        raise UnauthorizedException("User account is inactive or not found")

    return AuthenticatedContext(user=user, session=session)
