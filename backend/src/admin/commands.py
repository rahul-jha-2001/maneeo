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
