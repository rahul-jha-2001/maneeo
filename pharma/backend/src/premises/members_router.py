from uuid import UUID

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.identity.models import User
from src.identity.phone import normalize_in_phone
from src.premises.dependencies import PremisesContext, require_owner
from src.premises.models import Membership
from src.premises.schemas import MemberInviteRequest, MemberListResponse, MemberResponse
from src.shared.database import get_db_session
from src.shared.errors import Conflict, NotFound

members_router = APIRouter(prefix="/api/premises/{premises_id}/members", tags=["members"])


@members_router.get("", response_model=MemberListResponse)
async def list_members(
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> MemberListResponse:
    stmt = (
        select(Membership, User.phone_number)
        .outerjoin(User, Membership.user_id == User.id)
        .where(Membership.premises_id == ctx.premises.id)
        .order_by(Membership.created_at.asc())
    )
    rows = (await db.execute(stmt)).all()
    items = [
        MemberResponse(
            id=membership.id,
            user_id=membership.user_id,
            phone_number=phone_number,
            invited_phone=membership.invited_phone,
            role=membership.role,
            status=membership.status,
            created_at=membership.created_at,
        )
        for membership, phone_number in rows
    ]
    return MemberListResponse(items=items, total=len(items))


@members_router.post("", response_model=MemberResponse, status_code=status.HTTP_201_CREATED)
async def invite_member(
    body: MemberInviteRequest,
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> MemberResponse:
    phone = normalize_in_phone(body.phone)

    existing_invite = (
        await db.execute(
            select(Membership).where(
                Membership.premises_id == ctx.premises.id,
                Membership.invited_phone == phone,
                Membership.status == "invited",
            )
        )
    ).scalar_one_or_none()
    if existing_invite is not None:
        raise Conflict("invite_exists", "An active invite for this phone already exists")

    existing_user = (
        await db.execute(select(User).where(User.phone_number == phone))
    ).scalar_one_or_none()

    membership: Membership
    if existing_user is not None:
        existing_membership = (
            await db.execute(
                select(Membership).where(
                    Membership.premises_id == ctx.premises.id,
                    Membership.user_id == existing_user.id,
                )
            )
        ).scalar_one_or_none()
        if existing_membership is not None:
            if existing_membership.status == "active":
                raise Conflict("member_exists", "User is already a member of this premises")
            existing_membership.status = "active"
            existing_membership.role = body.role
            existing_membership.invited_phone = phone
            membership = existing_membership
        else:
            membership = Membership(
                premises_id=ctx.premises.id,
                user_id=existing_user.id,
                invited_phone=phone,
                role=body.role,
                status="active",
            )
            db.add(membership)
    else:
        membership = Membership(
            premises_id=ctx.premises.id,
            user_id=None,
            invited_phone=phone,
            role=body.role,
            status="invited",
        )
        db.add(membership)

    await db.flush()
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="membership.invited",
        entity_type="membership",
        entity_id=membership.id,
        after={
            "phone": phone,
            "role": membership.role,
            "status": membership.status,
        },
    )
    await db.commit()
    await db.refresh(membership)

    return MemberResponse(
        id=membership.id,
        user_id=membership.user_id,
        phone_number=existing_user.phone_number if existing_user is not None else None,
        invited_phone=membership.invited_phone,
        role=membership.role,
        status=membership.status,
        created_at=membership.created_at,
    )


@members_router.delete("/{membership_id}", status_code=status.HTTP_204_NO_CONTENT)
async def revoke_member(
    membership_id: UUID,
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    membership = (
        await db.execute(
            select(Membership).where(
                Membership.id == membership_id,
                Membership.premises_id == ctx.premises.id,
            )
        )
    ).scalar_one_or_none()
    if membership is None:
        raise NotFound("membership_not_found", "Membership not found")
    if membership.user_id == ctx.user.id or membership.role == "owner":
        raise Conflict("cannot_remove_owner", "Owner cannot be removed from the premises")

    before = {"status": membership.status, "role": membership.role}
    membership.status = "revoked"
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="membership.revoked",
        entity_type="membership",
        entity_id=membership.id,
        before=before,
        after={"status": "revoked", "role": membership.role},
    )
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
