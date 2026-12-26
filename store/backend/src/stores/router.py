import uuid

from fastapi import APIRouter, Depends, Query, Request, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import (
    AuthenticatedUser,
    get_current_user,
    get_revocation_checked_firebase_token,
)
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.stores.dependencies import TenantContext, require_permission, require_store_owner
from src.stores.schemas import (
    ApproveAccessRequest,
    JoinCodeResponse,
    MembershipDetailResponse,
    MembershipUpdateRequest,
    StoreAccessRequestAdminResponse,
    StoreAccessRequestCreate,
    StoreAccessRequestMineResponse,
    StoreAccessRequestResponse,
    StoreCreateRequest,
    StoreCreateResponse,
    StoreDetailResponse,
    UpdateStockPolicyRequest,
)
from src.stores.service import StoreService

stores_router = APIRouter(prefix="/api/v1/stores", tags=["stores"])
store_access_requests_router = APIRouter(
    prefix="/api/v1/store-access-requests", tags=["store-access-requests"]
)


def _get_request_id(request: Request) -> str:
    return getattr(request.state, "request_id", str(uuid.uuid4()))


# -------------------------------------------------------------------------
# Stores Router
# -------------------------------------------------------------------------


@stores_router.post(
    "",
    response_model=StoreCreateResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_store(
    payload: StoreCreateRequest,
    db: AsyncSession = Depends(get_db_session),
    auth_user: AuthenticatedUser = Depends(get_current_user),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> StoreCreateResponse:
    return await StoreService.create_store(
        db=db,
        auth_user=auth_user,
        request=payload,
        idempotency_key=idempotency_key,
    )


@stores_router.get("/current", response_model=StoreDetailResponse)
async def get_current_store(
    tenant: TenantContext = Depends(require_permission("store.read")),
) -> StoreDetailResponse:
    return StoreDetailResponse(
        id=tenant.store.id,
        name=tenant.store.name,
        currency_code=tenant.store.currency_code,
        store_type=tenant.store.store_type,
        stock_policy=tenant.store.stock_policy,
        created_at=tenant.store.created_at,
    )


@stores_router.put("/current/stock-policy", response_model=StoreDetailResponse)
async def update_store_stock_policy(
    payload: UpdateStockPolicyRequest,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_store_owner),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> StoreDetailResponse:
    return await StoreService.update_stock_policy(
        db=db,
        tenant=tenant,
        request=payload,
        idempotency_key=idempotency_key,
    )


@stores_router.get("/current/join-code", response_model=JoinCodeResponse)
async def get_store_join_code(
    tenant: TenantContext = Depends(require_permission("store.users.manage")),
) -> JoinCodeResponse:
    return await StoreService.get_join_code(tenant=tenant)


@stores_router.get(
    "/current/access-requests",
    response_model=list[StoreAccessRequestAdminResponse],
)
async def list_store_access_requests(
    status: str | None = Query(default=None),
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("store.users.manage")),
) -> list[StoreAccessRequestAdminResponse]:
    return await StoreService.list_access_requests(
        db=db,
        tenant=tenant,
        status_filter=status,
    )


@stores_router.post(
    "/current/access-requests/{request_id}/approve",
    response_model=StoreAccessRequestAdminResponse,
    # Granting, refusing or changing access: confirm the session is not revoked.
    dependencies=[Depends(get_revocation_checked_firebase_token)],
)
async def approve_store_access_request(
    request_id: uuid.UUID,
    payload: ApproveAccessRequest,
    request: Request,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("store.users.manage")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> StoreAccessRequestAdminResponse:
    return await StoreService.approve_access_request(
        db=db,
        tenant=tenant,
        request_id=request_id,
        payload=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        request_id_header=_get_request_id(request),
    )


@stores_router.post(
    "/current/access-requests/{request_id}/reject",
    response_model=StoreAccessRequestAdminResponse,
    # Granting, refusing or changing access: confirm the session is not revoked.
    dependencies=[Depends(get_revocation_checked_firebase_token)],
)
async def reject_store_access_request(
    request_id: uuid.UUID,
    request: Request,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("store.users.manage")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> StoreAccessRequestAdminResponse:
    return await StoreService.reject_access_request(
        db=db,
        tenant=tenant,
        request_id=request_id,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        request_id_header=_get_request_id(request),
    )


@stores_router.get(
    "/current/memberships",
    response_model=list[MembershipDetailResponse],
)
async def list_store_memberships(
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("store.users.manage")),
) -> list[MembershipDetailResponse]:
    return await StoreService.list_memberships(db=db, tenant=tenant)


@stores_router.patch(
    "/current/memberships/{membership_id}",
    response_model=MembershipDetailResponse,
    # Granting, refusing or changing access: confirm the session is not revoked.
    dependencies=[Depends(get_revocation_checked_firebase_token)],
)
async def update_store_membership(
    membership_id: uuid.UUID,
    payload: MembershipUpdateRequest,
    request: Request,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("store.users.manage")),
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> MembershipDetailResponse:
    return await StoreService.update_membership(
        db=db,
        tenant=tenant,
        membership_id=membership_id,
        payload=payload,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
        request_id_header=_get_request_id(request),
    )


# -------------------------------------------------------------------------
# Access Requests Router (user-scoped, outside tenant)
# -------------------------------------------------------------------------


@store_access_requests_router.post(
    "",
    response_model=StoreAccessRequestResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_access_request(
    payload: StoreAccessRequestCreate,
    request: Request,
    db: AsyncSession = Depends(get_db_session),
    auth_user: AuthenticatedUser = Depends(get_current_user),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> StoreAccessRequestResponse:
    return await StoreService.create_access_request(
        db=db,
        auth_user=auth_user,
        request=payload,
        idempotency_key=idempotency_key,
        request_id=_get_request_id(request),
    )


@store_access_requests_router.get(
    "/mine",
    response_model=list[StoreAccessRequestMineResponse],
)
async def list_my_access_requests(
    db: AsyncSession = Depends(get_db_session),
    auth_user: AuthenticatedUser = Depends(get_current_user),
) -> list[StoreAccessRequestMineResponse]:
    return await StoreService.list_my_access_requests(
        db=db,
        auth_user=auth_user,
    )
