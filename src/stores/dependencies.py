import uuid

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.shared.database import get_db_session
from src.shared.errors import (
    InvalidStoreContextException,
    StoreNotFoundException,
)
from src.stores.models import Store, StoreMembership


class TenantContext:
    def __init__(
        self,
        store: Store,
        membership: StoreMembership,
        user: AuthenticatedUser,
    ) -> None:
        self.store = store
        self.membership = membership
        self.user = user
        self.store_id = store.id
        self.user_id = user.id
        self.role = membership.role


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

    # Load active membership for the user and store
    membership = await db.scalar(
        select(StoreMembership).where(
            StoreMembership.store_id == store_id,
            StoreMembership.user_id == user.id,
        )
    )
    if not membership:
        # Return 404 store_not_found so callers cannot probe another store's existence
        raise StoreNotFoundException("Store not found or access not granted")

    store = await db.get(Store, store_id)
    if not store:
        raise StoreNotFoundException("Store not found")

    return TenantContext(
        store=store,
        membership=membership,
        user=user,
    )
