from datetime import datetime
from uuid import UUID
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, status
from sqlalchemy import delete, or_, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, extract_bearer_token, get_current_user
from src.identity.firebase import FirebaseTokenVerifier, get_token_verifier
from src.identity.models import PushDevice, User
from src.identity.phone import normalize_in_phone
from src.identity.schemas import Me, PushDeviceIn, UpdateMe
from src.identity.service import accept_invites, build_me, delete_account, is_last_admin
from src.properties.models import OrganizationMember
from src.shared.database import get_db_session
from src.shared.errors import Conflict, Forbidden
from src.shared.models import utc_now

router = APIRouter(prefix="/api", tags=["identity"])


@router.post("/auth/session", response_model=Me)
async def create_session(
    token: str = Depends(extract_bearer_token),
    verifier: FirebaseTokenVerifier = Depends(get_token_verifier),
    db: AsyncSession = Depends(get_db_session),
) -> Me:
    """Call after every login. Creates the account and accepts pending invites."""
    decoded = verifier.verify_token(token, check_revoked=True)
    phone = normalize_in_phone(decoded.phone_number)
    await db.execute(
        insert(User).values(firebase_uid=decoded.uid, phone=phone).on_conflict_do_nothing()
    )
    matches = (
        await db.scalars(
            select(User)
            .where(or_(User.firebase_uid == decoded.uid, User.phone == phone))
            .with_for_update()
        )
    ).all()
    if len(matches) != 1:
        raise Conflict("account_mismatch", "This login matches two accounts. Contact support.")
    user = matches[0]
    if not user.is_active:
        raise Forbidden("user_disabled", "User account is disabled")
    # Firebase just verified this number, so it identifies the person.
    user.firebase_uid = decoded.uid
    user.phone = phone
    await accept_invites(db, user)
    await db.commit()
    return await build_me(db, user)


@router.get("/me", response_model=Me)
async def get_me(
    current: CurrentUser = Depends(get_current_user), db: AsyncSession = Depends(get_db_session)
) -> Me:
    return await build_me(db, await db.get_one(User, current.id))


@router.patch("/me", response_model=Me)
async def update_me(
    body: UpdateMe,
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> Me:
    user = await db.get_one(User, current.id)
    if body.name is not None:
        user.display_name = body.name
    if body.language is not None:
        user.language = body.language
    await db.commit()
    return await build_me(db, user)


@router.delete("/me", status_code=status.HTTP_204_NO_CONTENT)
async def delete_me(
    current: CurrentUser = Depends(get_current_user), db: AsyncSession = Depends(get_db_session)
) -> None:
    """The app deletes the Firebase login itself after this succeeds."""
    owned = (
        await db.scalars(
            select(OrganizationMember.organization_id).where(
                OrganizationMember.user_id == current.id,
                OrganizationMember.role == "owner",
                OrganizationMember.status == "active",
            )
        )
    ).all()
    for organization_id in owned:
        other = await db.scalar(
            select(OrganizationMember.id)
            .where(
                OrganizationMember.organization_id == organization_id,
                OrganizationMember.role == "owner",
                OrganizationMember.status == "active",
                OrganizationMember.user_id != current.id,
            )
            .limit(1)
        )
        if other is None:
            raise Conflict("last_owner", "Add another owner before deleting this account")
    if await is_last_admin(db, current.id):
        raise Conflict("last_admin", "Add another admin before deleting this account")
    await delete_account(db, current.id, datetime.now(ZoneInfo("Asia/Kolkata")).date())
    await db.commit()


@router.put("/me/push-devices/{installation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def save_push_device(
    installation_id: UUID,
    body: PushDeviceIn,
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    # One phone belongs to whoever logged in last.
    await db.execute(
        delete(PushDevice).where(
            PushDevice.user_id != current.id,
            or_(
                PushDevice.installation_id == installation_id,
                PushDevice.fcm_token == body.fcm_token,
            ),
        )
    )
    values = {
        "platform": body.platform,
        "fcm_token": body.fcm_token,
        "updated_at": utc_now(),
    }
    await db.execute(
        insert(PushDevice)
        .values(user_id=current.id, installation_id=installation_id, **values)
        .on_conflict_do_update(index_elements=["user_id", "installation_id"], set_=values)
    )
    await db.commit()


@router.delete("/me/push-devices/{installation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_push_device(
    installation_id: UUID,
    current: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await db.execute(
        delete(PushDevice).where(
            PushDevice.user_id == current.id, PushDevice.installation_id == installation_id
        )
    )
    await db.commit()
