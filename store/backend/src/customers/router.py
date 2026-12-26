import uuid
from typing import Literal

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.customers.schemas import (
    CustomerListResponse,
    CustomerResponse,
    CustomerSummaryResponse,
)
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


@customers_router.get("", response_model=CustomerListResponse)
async def list_customers(
    q: str | None = None,
    credit_state: Literal["all", "has_credit", "overdue"] = "all",
    sort: Literal[
        "outstanding_desc", "recent_purchase_desc", "created_at_desc", "name_asc"
    ] = "outstanding_desc",
    limit: int = 50,
    cursor: str | None = None,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.read")),
) -> CustomerListResponse:
    return await CustomerService.list_customers(
        db=db,
        tenant=tenant,
        q=q,
        credit_state=credit_state,
        sort=sort,
        limit=limit,
        cursor=cursor,
    )


@customers_router.get("/{customer_id}", response_model=CustomerSummaryResponse)
async def get_customer(
    customer_id: uuid.UUID,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.read")),
) -> CustomerSummaryResponse:
    return await CustomerService.get_customer_summary(
        db=db,
        tenant=tenant,
        customer_id=customer_id,
    )
