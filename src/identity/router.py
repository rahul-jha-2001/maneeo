import uuid

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import AuthenticatedContext, get_current_auth
from src.identity.schemas import (
    LoginRequest,
    RefreshRequest,
    RefreshTokenResponse,
    RegisterRequest,
    SessionResponse,
    TokenResponse,
)
from src.identity.service import IdentityService
from src.shared.database import get_db_session

auth_router = APIRouter(prefix="/api/v1/auth", tags=["auth"])
sessions_router = APIRouter(prefix="/api/v1/sessions", tags=["sessions"])


@auth_router.post(
    "/register",
    response_model=TokenResponse,
    status_code=status.HTTP_201_CREATED,
)
async def register(
    request: RegisterRequest,
    db: AsyncSession = Depends(get_db_session),
) -> TokenResponse:
    return await IdentityService.register(db, request)


@auth_router.post("/login", response_model=TokenResponse)
async def login(
    request: LoginRequest,
    db: AsyncSession = Depends(get_db_session),
) -> TokenResponse:
    return await IdentityService.login(db, request)


@auth_router.post("/refresh", response_model=RefreshTokenResponse)
async def refresh_token(
    request: RefreshRequest,
    db: AsyncSession = Depends(get_db_session),
) -> RefreshTokenResponse:
    return await IdentityService.refresh_token(db, request.refresh_token)


@auth_router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(
    auth: AuthenticatedContext = Depends(get_current_auth),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await IdentityService.logout(db, auth.session_id)


@sessions_router.get("", response_model=list[SessionResponse])
async def list_sessions(
    auth: AuthenticatedContext = Depends(get_current_auth),
    db: AsyncSession = Depends(get_db_session),
) -> list[SessionResponse]:
    return await IdentityService.list_sessions(db, auth.user_id, auth.session_id)


@sessions_router.delete("/{session_id}", status_code=status.HTTP_204_NO_CONTENT)
async def revoke_session(
    session_id: uuid.UUID,
    auth: AuthenticatedContext = Depends(get_current_auth),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await IdentityService.revoke_session(db, auth.user_id, session_id)


@sessions_router.delete("", status_code=status.HTTP_204_NO_CONTENT)
async def revoke_all_other_sessions(
    auth: AuthenticatedContext = Depends(get_current_auth),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await IdentityService.revoke_all_other_sessions(db, auth.user_id, auth.session_id)
