import uuid
from typing import Annotated

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import AuthenticatedContext, get_current_auth
from src.identity.models import DeviceSession, User
from src.shared.database import get_db_session
from src.shared.errors import ForbiddenException, NotFoundException, ValidationException
from src.stores.models import Store, StoreMembership


class TenantContext:
    def __init__(
        self,
        store: Store,
        membership: StoreMembership,
        user: User,
        session: DeviceSession,
    ) -> None:
        self.store = store
        self.membership = membership
        self.user = user
        self.session = session
        self.store_id = store.id
        self.user_id = user.id


async def get_current_tenant(
    x_store_id: Annotated[str | None, Header(alias="X-Store-ID")] = None,
    auth: AuthenticatedContext = Depends(get_current_auth),
    db: AsyncSession = Depends(get_db_session),
) -> TenantContext:
    if not x_store_id:
        raise ValidationException("Missing required X-Store-ID header")

    try:
        store_id = uuid.UUID(x_store_id.strip())
    except ValueError:
        raise ValidationException("Invalid X-Store-ID UUID format") from None

    membership = await db.scalar(
        select(StoreMembership).where(
            StoreMembership.store_id == store_id,
            StoreMembership.user_id == auth.user_id,
        )
    )
    if not membership:
        raise ForbiddenException("Access to this store is forbidden")

    store = await db.get(Store, store_id)
    if not store:
        raise NotFoundException("Store not found")

    return TenantContext(
        store=store,
        membership=membership,
        user=auth.user,
        session=auth.session,
    )
