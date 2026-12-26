import uuid

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import (
    AuthenticatedUser,
    get_current_user,
    get_revocation_checked_firebase_token,
)
from src.identity.firebase import DecodedFirebaseToken, FirebaseUserAdmin, get_user_admin
from src.identity.schemas import (
    AccountDeletionResponse,
    BootstrapRequest,
    BootstrapResponse,
    MeResponse,
)
from src.identity.service import IdentityService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key

auth_router = APIRouter(prefix="/api/v1/auth", tags=["auth"])


@auth_router.post(
    "/bootstrap",
    response_model=BootstrapResponse,
    status_code=status.HTTP_200_OK,
)
async def bootstrap(
    payload: BootstrapRequest,
    # Sign-in is where a disabled or signed-out account must be caught.
    token_data: DecodedFirebaseToken = Depends(get_revocation_checked_firebase_token),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    db: AsyncSession = Depends(get_db_session),
) -> BootstrapResponse:
    return await IdentityService.bootstrap(
        db=db,
        token_data=token_data,
        request=payload,
        idempotency_key=idempotency_key,
    )


@auth_router.get(
    "/me",
    response_model=MeResponse,
    status_code=status.HTTP_200_OK,
)
async def get_me(
    user: AuthenticatedUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> MeResponse:
    return await IdentityService.get_me(
        db=db,
        auth_user=user,
    )


@auth_router.delete(
    "/me",
    response_model=AccountDeletionResponse,
    status_code=status.HTTP_200_OK,
    dependencies=[Depends(get_revocation_checked_firebase_token)],
)
async def delete_account(
    user: AuthenticatedUser = Depends(get_current_user),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    user_admin: FirebaseUserAdmin = Depends(get_user_admin),
    db: AsyncSession = Depends(get_db_session),
) -> AccountDeletionResponse:
    return await IdentityService.delete_account(
        db=db,
        auth_user=user,
        idempotency_key=idempotency_key,
        user_admin=user_admin,
    )
