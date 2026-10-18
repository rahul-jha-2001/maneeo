import uuid
from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Header, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.checkout_service import CheckoutService
from src.billing.draft_sync_schemas import DraftSyncRequest, DraftSyncResponse
from src.billing.draft_sync_service import DraftSyncService
from src.billing.schemas import (
    AddBillLineRequest,
    BillCostResponse,
    BillListResponse,
    BillResponse,
    CheckoutRequest,
    TransferOwnerDeviceRequest,
    UpdateBillLineRequest,
    UpdateBillRequest,
)
from src.billing.service import BillingService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.shared.errors import ValidationException
from src.stores.dependencies import TenantContext, require_permission

billing_router = APIRouter(prefix="/api/v1/bills", tags=["billing"])


def _device_id_header(
    x_device_id: uuid.UUID | None = Header(None, alias="X-Device-ID"),
) -> uuid.UUID | None:
    """Optional co-ordinating device ID for draft ownership claim/enforcement."""
    return x_device_id


@billing_router.post("", response_model=BillResponse, status_code=status.HTTP_201_CREATED)
async def create_draft(
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.create")),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    device_id: uuid.UUID | None = Depends(_device_id_header),
) -> BillResponse:
    res = await BillingService.create_draft(
        db=db,
        tenant=tenant,
        idempotency_key=idempotency_key,
        device_id=device_id,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.get("", response_model=BillListResponse)
async def list_bills(
    status: str | None = None,
    sort: Literal["number_desc", "updated_at_desc"] = "number_desc",
    limit: int = 50,
    cursor: str | None = None,
    customer_id: uuid.UUID | None = None,
    method: Literal["cash", "upi", "credit"] | None = None,
    settlement_status: Literal["paid", "outstanding"] | None = None,
    q: str | None = None,
    date_from: date | None = None,
    date_to: date | None = None,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.read")),
) -> BillListResponse:
    if date_from is not None and date_to is not None and date_from > date_to:
        raise ValidationException(
            "date_from must not be after date_to",
            details={"date_from": date_from.isoformat(), "date_to": date_to.isoformat()},
        )
    return await BillingService.list_bills(
        db=db,
        tenant=tenant,
        status=status,
        sort=sort,
        limit=limit,
        cursor=cursor,
        customer_id=customer_id,
        method=method,
        settlement_status=settlement_status,
        q=q,
        date_from=date_from,
        date_to=date_to,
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


@billing_router.get("/{bill_id}/cost", response_model=BillCostResponse)
async def get_bill_cost(
    bill_id: uuid.UUID,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("store.manage")),
) -> BillCostResponse:
    return await BillingService.get_bill_cost(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
    )


@billing_router.patch("/{bill_id}", response_model=BillResponse)
async def rename_draft(
    bill_id: uuid.UUID,
    payload: UpdateBillRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    device_id: uuid.UUID | None = Depends(_device_id_header),
) -> BillResponse:
    res = await BillingService.update_draft(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        device_id=device_id,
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
    device_id: uuid.UUID | None = Depends(_device_id_header),
) -> BillResponse:
    res = await BillingService.add_line(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        device_id=device_id,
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
    device_id: uuid.UUID | None = Depends(_device_id_header),
) -> BillResponse:
    res = await BillingService.update_line_quantity(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        line_id=line_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        device_id=device_id,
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
    device_id: uuid.UUID | None = Depends(_device_id_header),
) -> BillResponse:
    res = await BillingService.delete_line(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        line_id=line_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        device_id=device_id,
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
    device_id: uuid.UUID | None = Depends(_device_id_header),
) -> BillResponse:
    res = await BillingService.cancel_bill(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        device_id=device_id,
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
    device_id: uuid.UUID | None = Depends(_device_id_header),
    draft_sequence: int | None = Header(None, alias="X-Draft-Sequence"),
) -> BillResponse:
    res = await CheckoutService.checkout(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        request=payload,
        device_id=device_id,
        draft_sequence=draft_sequence,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res


@billing_router.post("/draft-sync", response_model=DraftSyncResponse)
async def draft_sync(
    request: DraftSyncRequest,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    x_device_id: uuid.UUID = Header(..., alias="X-Device-ID"),
) -> DraftSyncResponse:
    return await DraftSyncService.process_batch(
        db=db, tenant=tenant, device_id=x_device_id, request=request
    )


@billing_router.put("/{bill_id}/owner-device", response_model=BillResponse)
async def transfer_owner_device(
    bill_id: uuid.UUID,
    payload: TransferOwnerDeviceRequest,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("billing.update")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> BillResponse:
    res = await BillingService.transfer_owner_device(
        db=db,
        tenant=tenant,
        bill_id=bill_id,
        request=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{res.version}"'
    return res
