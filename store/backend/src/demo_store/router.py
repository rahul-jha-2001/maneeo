import uuid

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.demo_store.schemas import DemoStoreSeedResponse
from src.demo_store.service import DemoStoreService
from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.shared.config import Settings, get_settings
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key

demo_store_router = APIRouter(prefix="/api/v1/demo-store", tags=["demo-store"])


@demo_store_router.post(
    "/seed",
    response_model=DemoStoreSeedResponse,
    status_code=status.HTTP_201_CREATED,
)
async def seed_demo_store(
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    auth_user: AuthenticatedUser = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> DemoStoreSeedResponse:
    result = await DemoStoreService.seed(db, auth_user, settings, idempotency_key)
    if result.action == "existing":
        response.status_code = status.HTTP_200_OK
    return result
