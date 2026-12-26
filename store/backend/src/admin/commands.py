import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.demo_store.schemas import DemoStoreSeedResponse
from src.demo_store.service import DemoStoreService
from src.identity.dependencies import AuthenticatedUser
from src.identity.models import User
from src.shared.config import Settings


class AdminCommandError(Exception):
    """An operator mistake, reported as a message without a traceback."""


async def seed_demo_store(
    db: AsyncSession, firebase_uid: str, settings: Settings
) -> DemoStoreSeedResponse:
    """Seed the Demo Shop for an existing user, as POST /api/v1/demo-store/seed does.

    The HTTP endpoint needs the user's own Firebase ID token and the UID on the
    DEMO_STORE_ALLOWED_FIREBASE_UIDS list. Here the operator's shell access is the
    authorization, so seeding is enabled for exactly this one UID.
    """
    user = await db.scalar(select(User).where(User.firebase_uid == firebase_uid))
    if user is None:
        raise AdminCommandError(
            f"No user with Firebase UID {firebase_uid}. Sign in once from the app first, "
            "so the account exists in this database."
        )
    if not user.is_active:
        raise AdminCommandError(f"The user with Firebase UID {firebase_uid} is disabled.")

    auth_user = AuthenticatedUser(
        id=user.id, firebase_uid=user.firebase_uid, phone_number=user.phone_number
    )
    scoped = settings.model_copy(
        update={
            "DEMO_STORE_SEEDING_ENABLED": True,
            "DEMO_STORE_ALLOWED_FIREBASE_UIDS": [firebase_uid],
        }
    )
    return await DemoStoreService.seed(db, auth_user, scoped, uuid.uuid4())


async def whatsapp_retire(db: AsyncSession, cid: uuid.UUID, reason: str) -> None:
    from src.bot.onboarding.models import StoreWhatsAppConnection
    from src.bot.onboarding.provisioning import disconnect

    if not reason.strip():
        raise AdminCommandError("A retirement reason is required.")
    c = await db.get(StoreWhatsAppConnection, cid, with_for_update=True)
    if not c:
        raise AdminCommandError("Unknown WhatsApp connection.")
    if c.status != "retired":
        await disconnect(db, c, reason.strip())


async def whatsapp_import(
    db: AsyncSession, store_id: uuid.UUID, waba_id: str, phone_number_id: str, token: str
) -> uuid.UUID:
    """Link a Cloud API number the operator already owns to a store, for testing.

    Shops connect through Embedded Signup. This path skips signup for a number in the
    operator's own WhatsApp account: it checks the number and token with Meta, subscribes
    the app to the account and stores the token like a completed signup would.
    """
    from src.bot.onboarding import credentials
    from src.bot.onboarding import meta_client as meta
    from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
    from src.bot.onboarding.provisioning import lock_waba
    from src.shared.models import utc_now
    from src.stores.models import Store

    waba_id, phone_number_id, token = waba_id.strip(), phone_number_id.strip(), token.strip()
    if not (waba_id and phone_number_id and token):
        raise AdminCommandError("The WhatsApp account ID, phone number ID and token are required.")
    if await db.get(Store, store_id) is None:
        raise AdminCommandError(f"No store with ID {store_id}.")
    current = await db.scalar(
        select(Connection).where(
            Connection.status != "retired",
            (Connection.store_id == store_id)
            | (Connection.meta_phone_number_id == phone_number_id),
        )
    )
    if current:
        raise AdminCommandError(
            f"Connection {current.id} already uses this store or number. Retire it first."
        )
    try:
        number = next(
            (n for n in await meta.numbers(waba_id, token) if n.get("id") == phone_number_id),
            None,
        )
    except meta.MetaError as error:
        raise AdminCommandError(
            f"Meta rejected the phone number lookup (code {error.code})."
        ) from None
    if number is None or not number.get("display_phone_number"):
        raise AdminCommandError("That phone number ID is not in this WhatsApp account.")

    await lock_waba(db, waba_id)
    try:
        await meta.subscribe(waba_id, token)
    except meta.MetaError as error:
        raise AdminCommandError(
            f"Meta rejected the app subscription (code {error.code})."
        ) from None
    secret = credentials.seal(store_id, token)
    db.add(secret)
    await db.flush()
    now = utc_now()
    connection = Connection(
        store_id=store_id,
        meta_phone_number_id=phone_number_id,
        meta_waba_id=waba_id,
        display_phone_number=number["display_phone_number"],
        verified_name=number.get("verified_name"),
        credential_ref=secret.id,
        status="active",
        provisioning_step="ready",
        provisioning_deadline=now,
        last_progress_at=now,
        activated_at=now,
    )
    db.add(connection)
    await db.commit()
    return connection.id


async def whatsapp_list(db: AsyncSession) -> list[str]:
    from src.bot.onboarding.models import StoreWhatsAppConnection as Connection

    rows = await db.execute(
        select(
            Connection.id,
            Connection.store_id,
            Connection.display_phone_number,
            Connection.status,
            Connection.provisioning_step,
        ).order_by(Connection.created_at)
    )
    return ["\t".join(map(str, row)) for row in rows]
