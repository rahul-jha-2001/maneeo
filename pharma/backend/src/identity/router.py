from typing import Literal, cast

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.identity.dependencies import extract_bearer_token
from src.identity.firebase import FirebaseTokenVerifier, get_token_verifier
from src.identity.models import User
from src.identity.phone import normalize_in_phone
from src.identity.schemas import SessionPremisesItem, SessionResponse
from src.premises.models import Membership, Premises
from src.shared.database import get_db_session
from src.shared.errors import Forbidden

auth_router = APIRouter(prefix="/api/auth", tags=["auth"])


@auth_router.post("/session", response_model=SessionResponse)
async def create_session(
    token: str = Depends(extract_bearer_token),
    verifier: FirebaseTokenVerifier = Depends(get_token_verifier),
    db: AsyncSession = Depends(get_db_session),
) -> SessionResponse:
    decoded = verifier.verify_token(token, check_revoked=True)
    phone = normalize_in_phone(decoded.phone_number)

    user = (
        await db.execute(select(User).where(User.firebase_uid == decoded.uid))
    ).scalar_one_or_none()
    if user is None:
        # The phone number is the identity: invites go to phones, and Firebase
        # has just verified this one. A known phone arriving with a new Firebase
        # uid (account deleted and recreated) is the same user, so re-link it
        # instead of inserting a duplicate that the unique phone index rejects.
        user = (
            await db.execute(select(User).where(User.phone_number == phone).with_for_update())
        ).scalar_one_or_none()
        if user is not None:
            user.firebase_uid = decoded.uid
        else:
            user = User(firebase_uid=decoded.uid, phone_number=phone, is_active=True)
            db.add(user)
        await db.flush()
    if not user.is_active:
        raise Forbidden("user_disabled", "User account is disabled")

    pending_invites = (
        (
            await db.execute(
                select(Membership).where(
                    Membership.invited_phone == user.phone_number,
                    Membership.status == "invited",
                    Membership.user_id.is_(None),
                )
            )
        )
        .scalars()
        .all()
    )

    for invite in pending_invites:
        existing = (
            await db.execute(
                select(Membership).where(
                    Membership.premises_id == invite.premises_id,
                    Membership.user_id == user.id,
                )
            )
        ).scalar_one_or_none()
        if existing is not None:
            existing.status = "active"
            invite.status = "revoked"
        else:
            invite.user_id = user.id
            invite.status = "active"
        record_audit(
            db,
            premises_id=invite.premises_id,
            actor=f"user:{user.id}",
            action="membership.accepted",
            entity_type="membership",
            entity_id=invite.id,
            after={"user_id": str(user.id), "role": invite.role, "status": "active"},
        )

    await db.commit()

    rows = (
        await db.execute(
            select(Premises, Membership.role)
            .join(Membership, Membership.premises_id == Premises.id)
            .where(
                Membership.user_id == user.id,
                Membership.status == "active",
                Premises.closed_at.is_(None),
            )
            .order_by(Premises.created_at.asc())
        )
    ).all()

    premises_items = [
        SessionPremisesItem(
            id=p.id,
            name=p.name,
            slug=p.slug,
            role=cast(Literal["owner", "staff"], role),
        )
        for p, role in rows
    ]
    return SessionResponse(
        user_id=user.id,
        phone_number=user.phone_number,
        premises=premises_items,
    )
