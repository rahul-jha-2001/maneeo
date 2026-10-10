import uuid
from typing import Literal

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.checkout_service import CheckoutService
from src.billing.schemas import (
    AddBillLineRequest,
    BillListResponse,
    BillResponse,
    CheckoutRequest,
    UpdateBillLineRequest,
    UpdateBillRequest,
)
from src.billing.service import BillingService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.stores.dependencies import TenantContext, require_permission

billing_router = APIRouter(prefix="/api/v1/bills", tags=["billing"])


@billing_router.post("", response_model=BillResponse, status_code=status.HTTP_201_CREATED)
async def create_draft(
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.create")),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.create_draft(
        db=db,
        tenant=tenant,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.get("", response_model=BillListResponse)
async def list_bills(
    status: str | None = None,
    sort: Literal["number_desc", "updated_at_desc"] = "number_desc",
    limit: int = 50,
    cursor: str | None = None,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.read")),
) -> BillListResponse:
    return await BillingService.list_bills(
        db=db,
        tenant=tenant,
        status=status,
        sort=sort,
        limit=limit,
        cursor=cursor,
    )


@billing_router.get("/{bill_id}", response_model=BillResponse)
async def get_bill(
    bill_id: uuid.UUID,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.read")),
) -> BillResponse:
    res = await BillingService.get_bill(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.patch("/{bill_id}", response_model=BillResponse)
async def rename_draft(
    bill_id: uuid.UUID,
    payload: UpdateBillRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.update_draft(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.post("/{bill_id}/lines", response_model=BillResponse)
async def add_line(
    bill_id: uuid.UUID,
    payload: AddBillLineRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.add_line(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.patch("/{bill_id}/lines/{line_id}", response_model=BillResponse)
async def update_line_quantity(
    bill_id: uuid.UUID,
    line_id: uuid.UUID,
    payload: UpdateBillLineRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.update_line_quantity(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        line_id=line_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.delete("/{bill_id}/lines/{line_id}", response_model=BillResponse)
async def delete_line(
    bill_id: uuid.UUID,
    line_id: uuid.UUID,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.delete_line(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        line_id=line_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.post("/{bill_id}/cancel", response_model=BillResponse)
async def cancel_bill(
    bill_id: uuid.UUID,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.cancel")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.cancel_bill(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.post("/{bill_id}/checkout", response_model=BillResponse)
async def checkout_bill(
    bill_id: uuid.UUID,
    payload: CheckoutRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.complete")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await CheckoutService.checkout(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        request=payload,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.post("/{bill_id}/complete", response_model=BillResponse)
async def complete_bill(
    bill_id: uuid.UUID,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.complete")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.complete_bill(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res
