import uuid
from dataclasses import dataclass

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.firebase import (
    DecodedFirebaseToken,
    FirebaseTokenVerifier,
    get_token_verifier,
)
from src.identity.models import User
from src.shared.database import get_db_session
from src.shared.errors import (
    AuthenticationRequiredException,
    InvalidAuthTokenException,
    PhoneNumberConflictException,
    UserDisabledException,
)
from src.shared.observability.logging import bind_request_context
from src.shared.transaction_locks import acquire_text_advisory_locks


@dataclass(frozen=True)
class AuthenticatedUser:
    id: uuid.UUID
    firebase_uid: str
    phone_number: str


def get_bearer_token(
    authorization: str | None = Header(None, alias="Authorization"),
) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise AuthenticationRequiredException()
    token = authorization.split(" ", 1)[1].strip()
    if not token:
        raise AuthenticationRequiredException()
    return token


def get_verified_firebase_token(
    token: str = Depends(get_bearer_token),
    verifier: FirebaseTokenVerifier = Depends(get_token_verifier),
) -> DecodedFirebaseToken:
    # Local check only: our own tables decide what the user may do on every
    # request (is_active, membership, role), so a removed user is refused at
    # once without asking Firebase.
    return verifier.verify_token(token)


def get_revocation_checked_firebase_token(
    token: str = Depends(get_bearer_token),
    verifier: FirebaseTokenVerifier = Depends(get_token_verifier),
) -> DecodedFirebaseToken:
    """Also ask Firebase whether the account was disabled or signed out everywhere.

    A network call, so it guards only sign-in and sensitive account actions:
    elsewhere a revoked token works until it expires (at most an hour).
    """
    return verifier.verify_token(token, check_revoked=True)


async def get_current_user(
    token_data: DecodedFirebaseToken = Depends(get_verified_firebase_token),
    db: AsyncSession = Depends(get_db_session),
) -> AuthenticatedUser:
    user = await db.scalar(select(User).where(User.firebase_uid == token_data.uid))
    if not user:
        raise InvalidAuthTokenException(
            "User account does not exist. Please bootstrap your account."
        )

    if not user.is_active:
        raise UserDisabledException()

    # Synchronize phone number if changed in Firebase
    if user.phone_number != token_data.phone_number:
        if token_data.phone_number:
            await acquire_text_advisory_locks(db, [f"user:phone:{token_data.phone_number}"])
        conflict = await db.scalar(
            select(User.id).where(
                User.phone_number == token_data.phone_number,
                User.id != user.id,
            )
        )
        if conflict:
            raise PhoneNumberConflictException()
        user.phone_number = token_data.phone_number
        try:
            await db.commit()
        except IntegrityError:
            await db.rollback()
            raise PhoneNumberConflictException() from None

    bind_request_context(user_id=str(user.id))
    return AuthenticatedUser(
        id=user.id,
        firebase_uid=user.firebase_uid,
        phone_number=user.phone_number,
    )
