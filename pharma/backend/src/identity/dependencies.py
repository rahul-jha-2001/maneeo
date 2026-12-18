from dataclasses import dataclass
from uuid import UUID

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.firebase import (
    DecodedFirebaseToken,
    FirebaseTokenVerifier,
    get_token_verifier,
)
from src.identity.models import User
from src.shared.database import get_db_session
from src.shared.errors import Forbidden, Unauthorized


@dataclass(frozen=True)
class AuthenticatedUser:
    id: UUID
    phone_number: str


def extract_bearer_token(authorization: str | None = Header(default=None)) -> str:
    if not authorization:
        raise Unauthorized("authentication_required", "Authentication required")
    parts = authorization.split(" ", 1)
    if len(parts) != 2 or parts[0].lower() != "bearer" or not parts[1].strip():
        raise Unauthorized("authentication_required", "Bearer token required")
    return parts[1].strip()


def get_decoded_token(
    token: str = Depends(extract_bearer_token),
    verifier: FirebaseTokenVerifier = Depends(get_token_verifier),
) -> DecodedFirebaseToken:
    return verifier.verify_token(token, check_revoked=False)


async def get_current_user(
    decoded: DecodedFirebaseToken = Depends(get_decoded_token),
    db: AsyncSession = Depends(get_db_session),
) -> AuthenticatedUser:
    result = await db.execute(select(User).where(User.firebase_uid == decoded.uid))
    user = result.scalar_one_or_none()
    if user is None:
        raise Unauthorized(
            "account_not_found",
            "Account not found. Call POST /api/auth/session first.",
        )
    if not user.is_active:
        raise Forbidden("user_disabled", "User account is disabled")
    return AuthenticatedUser(id=user.id, phone_number=user.phone_number)
