import uuid
from collections.abc import Callable, Coroutine
from typing import Any

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.shared.database import get_db_session
from src.shared.errors import (
    InvalidStoreContextException,
    PermissionDeniedException,
    StoreNotFoundException,
)
from src.shared.observability.logging import bind_request_context
from src.stores.models import Role, Store, StoreMembership

ALL_PERMISSIONS: frozenset[str] = frozenset(
    {
        "store.read",
        "store.manage",
        "store.users.manage",
        "catalog.read",
        "catalog.write",
        "inventory.read",
        "inventory.adjust",
        "billing.read",
        "billing.create",
        "billing.update",
        "billing.complete",
        "billing.cancel",
        "imports.execute",
        "orders.read",
        "orders.manage",
        "orders.pack",
    }
)

ROLE_PERMISSIONS: dict[str, frozenset[str]] = {
    "inventory": frozenset(
        {
            "store.read",
            "catalog.read",
            "catalog.write",
            "inventory.read",
            "inventory.adjust",
        }
    ),
    "cashier": frozenset(
        {
            "store.read",
            "catalog.read",
            "billing.read",
            "billing.create",
            "billing.update",
            "billing.complete",
            "billing.cancel",
            "orders.read",
            "orders.manage",
            "orders.pack",
        }
    ),
}


class TenantContext:
    def __init__(
        self,
        store: Store,
        membership: StoreMembership,
        user: AuthenticatedUser,
        is_owner: bool,
        role_codes: frozenset[str],
        permissions: frozenset[str],
    ) -> None:
        self.store = store
        self.membership = membership
        self.user = user
        self.store_id = store.id
        self.user_id = user.id
        self.is_owner = is_owner
        self.role_codes = role_codes
        self.permissions = permissions
        # Backwards-compatibility for existing service references
        self.role = "owner" if is_owner else (sorted(role_codes)[0] if role_codes else "staff")


async def get_current_tenant(
    x_store_id: str | None = Header(None, alias="X-Store-ID"),
    user: AuthenticatedUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> TenantContext:
    if not x_store_id or not x_store_id.strip():
        raise InvalidStoreContextException("Missing required X-Store-ID header")

    try:
        store_id = uuid.UUID(x_store_id.strip())
    except ValueError:
        raise InvalidStoreContextException("Invalid X-Store-ID UUID format") from None

    # Load active membership for the user and store with roles and permissions
    membership = await db.scalar(
        select(StoreMembership)
        .options(selectinload(StoreMembership.roles).selectinload(Role.permissions))
        .where(
            StoreMembership.store_id == store_id,
            StoreMembership.user_id == user.id,
            StoreMembership.status == "active",
        )
    )
    if not membership:
        # Return 404 store_not_found so callers cannot probe another store's existence
        raise StoreNotFoundException("Store not found or access not granted")

    store = await db.get(Store, store_id)
    if not store:
        raise StoreNotFoundException("Store not found")

    is_owner = membership.membership_type == "owner"
    if is_owner:
        role_codes = frozenset({"owner"})
        permissions = ALL_PERMISSIONS
    else:
        role_codes = frozenset(r.code for r in membership.roles)
        permissions = frozenset(p.code for r in membership.roles for p in r.permissions)

    bind_request_context(store_id=str(store.id), role=",".join(sorted(role_codes)))
    return TenantContext(
        store=store,
        membership=membership,
        user=user,
        is_owner=is_owner,
        role_codes=role_codes,
        permissions=permissions,
    )


def require_permission(
    permission: str,
) -> Callable[..., Coroutine[Any, Any, TenantContext]]:
    async def _permission_dependency(
        tenant: TenantContext = Depends(get_current_tenant),
    ) -> TenantContext:
        if permission not in tenant.permissions:
            raise PermissionDeniedException(f"Missing required permission: {permission}")
        return tenant

    return _permission_dependency


async def require_store_owner(
    tenant: TenantContext = Depends(get_current_tenant),
) -> TenantContext:
    if not tenant.is_owner:
        raise PermissionDeniedException("Only the store owner can perform this operation")
    return tenant
