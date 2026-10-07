from fastapi import APIRouter, Depends

from src.stores.dependencies import TenantContext, get_current_tenant
from src.stores.schemas import StoreDetailResponse

stores_router = APIRouter(prefix="/api/v1/stores", tags=["stores"])


@stores_router.get("/current", response_model=StoreDetailResponse)
async def get_current_store(
    tenant: TenantContext = Depends(get_current_tenant),
) -> StoreDetailResponse:
    return StoreDetailResponse(
        id=tenant.store.id,
        name=tenant.store.name,
        currency_code=tenant.store.currency_code,
        created_at=tenant.store.created_at,
    )
