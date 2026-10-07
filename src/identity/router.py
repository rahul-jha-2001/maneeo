import uuid

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import (
    AuthenticatedUser,
    get_current_user,
    get_verified_firebase_token,
)
from src.identity.firebase import DecodedFirebaseToken
from src.identity.schemas import BootstrapRequest, BootstrapResponse, MeResponse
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
    token_data: DecodedFirebaseToken = Depends(get_verified_firebase_token),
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
