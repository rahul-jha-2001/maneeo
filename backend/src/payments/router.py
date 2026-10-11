import uuid

from fastapi import APIRouter, Depends, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.payments.schemas import PaymentProfileResponse, UpdatePaymentProfileRequest
from src.payments.service import PaymentProfileService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.stores.dependencies import (
    TenantContext,
    require_permission,
    require_store_owner,
)

payments_router = APIRouter(prefix="/api/v1/store-payment-profile", tags=["payments"])


@payments_router.get("", response_model=PaymentProfileResponse)
async def get_payment_profile(
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.complete")),
) -> PaymentProfileResponse:
    res = await PaymentProfileService.get_profile(db=db, tenant=tenant)
    response.headers["ETag"] = f'"{res.version}"'
    return res


@payments_router.put("", response_model=PaymentProfileResponse)
async def update_payment_profile(
    payload: UpdatePaymentProfileRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_store_owner),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> PaymentProfileResponse:
    res = await PaymentProfileService.update_profile(
        db=db,
        tenant=tenant,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res
