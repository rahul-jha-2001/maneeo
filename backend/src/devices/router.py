import uuid

from fastapi import APIRouter, Depends, Response
from sqlalchemy import delete, tuple_
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.devices.models import DevicePushToken
from src.devices.schemas import PushTokenRequest
from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.shared.database import get_db_session as get_db
from src.shared.models import utc_now
from src.stores.dependencies import TenantContext, get_current_tenant

devices_router = APIRouter(prefix="/api/v1/devices", tags=["devices"])


@devices_router.put("/push-token", status_code=204)
async def register_push_token(
    body: PushTokenRequest,
    tenant: TenantContext = Depends(get_current_tenant),
    db: AsyncSession = Depends(get_db),
) -> Response:
    now = utc_now()
    # An FCM token belongs to the app install: any other row holding it is stale.
    await db.execute(
        delete(DevicePushToken).where(
            DevicePushToken.fcm_token == body.fcm_token,
            tuple_(DevicePushToken.user_id, DevicePushToken.device_id)
            != tuple_(tenant.user_id, body.device_id),
        )
    )
    stmt = pg_insert(DevicePushToken).values(
        id=uuid.uuid4(),
        store_id=tenant.store_id,
        user_id=tenant.user_id,
        device_id=body.device_id,
        fcm_token=body.fcm_token,
        language=body.language,
        updated_at=now,
    )
    stmt = stmt.on_conflict_do_update(
        constraint="uq_device_push_tokens_user_device",
        set_={
            "store_id": stmt.excluded.store_id,
            "fcm_token": stmt.excluded.fcm_token,
            "language": stmt.excluded.language,
            "updated_at": stmt.excluded.updated_at,
        },
    )
    await db.execute(stmt)
    await db.commit()
    return Response(status_code=204)


@devices_router.delete("/push-token/{device_id}", status_code=204)
async def delete_push_token(
    device_id: uuid.UUID,
    user: AuthenticatedUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> Response:
    await db.execute(
        delete(DevicePushToken).where(
            DevicePushToken.user_id == user.id, DevicePushToken.device_id == device_id
        )
    )
    await db.commit()
    return Response(status_code=204)
