from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.customers.schemas import CustomerResponse
from src.customers.service import CustomerService
from src.shared.database import get_db_session
from src.stores.dependencies import TenantContext, require_permission

customers_router = APIRouter(prefix="/api/v1/customers", tags=["customers"])


@customers_router.get("/lookup", response_model=CustomerResponse)
async def lookup_customer(
    phone_number: str,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.complete")),
) -> CustomerResponse:
    return await CustomerService.lookup_by_phone(
        db=db,
        tenant=tenant,
        phone_number=phone_number,
    )
