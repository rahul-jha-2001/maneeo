from typing import Any

from fastapi import APIRouter, Depends, status
from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.premises.dependencies import PremisesContext, get_premises_context, require_owner
from src.premises.models import Membership, Premises
from src.premises.schemas import (
    ClosePremisesRequest,
    ClosePremisesResponse,
    PremisesCreate,
    PremisesResponse,
    PremisesUpdate,
)
from src.premises.slugs import make_slug, suffixed_slug, validate_slug
from src.shared.database import get_db_session
from src.shared.errors import Conflict, Forbidden, Unprocessable
from src.shared.models import utc_now

premises_router = APIRouter(prefix="/api/premises", tags=["premises"])


async def _slug_exists(db: AsyncSession, slug: str) -> bool:
    result = await db.execute(select(Premises.id).where(Premises.slug == slug))
    return result.scalar_one_or_none() is not None


async def _has_any_publication(db: AsyncSession, premises: Premises) -> bool:
    if premises.current_publication_id is not None:
        return True
    reg = (await db.execute(text("SELECT to_regclass('pharma.publications')"))).scalar_one()
    if reg is None:
        return False
    exists = (
        await db.execute(
            text("SELECT EXISTS (SELECT 1 FROM pharma.publications WHERE premises_id = :pid)"),
            {"pid": premises.id},
        )
    ).scalar_one()
    return bool(exists)


def _premises_snapshot(p: Premises) -> dict[str, Any]:
    return {
        "name": p.name,
        "slug": p.slug,
        "address_line1": p.address_line1,
        "address_line2": p.address_line2,
        "city": p.city,
        "pincode": p.pincode,
        "district": p.district,
        "jurisdiction": p.jurisdiction,
        "pharmacy_type": p.pharmacy_type,
        "contact_phone": p.contact_phone,
        "contact_email": p.contact_email,
    }


@premises_router.post("", response_model=PremisesResponse, status_code=status.HTTP_201_CREATED)
async def create_premises(
    body: PremisesCreate,
    user: AuthenticatedUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> Premises:
    if body.slug is not None:
        slug = validate_slug(body.slug)
        if await _slug_exists(db, slug):
            raise Conflict("slug_taken", "Slug is already in use")
    else:
        base = make_slug(body.name)
        slug = base
        counter = 2
        while await _slug_exists(db, slug):
            slug = suffixed_slug(base, counter)
            counter += 1

    premises = Premises(
        slug=slug,
        name=body.name.strip(),
        address_line1=body.address_line1,
        address_line2=body.address_line2,
        city=body.city,
        pincode=body.pincode,
        district=body.district,
        jurisdiction=body.jurisdiction,
        pharmacy_type=body.pharmacy_type,
        contact_phone=body.contact_phone,
        contact_email=body.contact_email,
    )
    db.add(premises)
    await db.flush()

    membership = Membership(
        premises_id=premises.id,
        user_id=user.id,
        role="owner",
        status="active",
    )
    db.add(membership)

    record_audit(
        db,
        premises_id=premises.id,
        actor=f"user:{user.id}",
        action="premises.created",
        entity_type="premises",
        entity_id=premises.id,
        after=_premises_snapshot(premises),
    )
    await db.commit()
    await db.refresh(premises)
    return premises


@premises_router.get("/{premises_id}", response_model=PremisesResponse)
async def get_premises(
    ctx: PremisesContext = Depends(get_premises_context),
) -> Premises:
    return ctx.premises


@premises_router.patch("/{premises_id}", response_model=PremisesResponse)
async def update_premises(
    body: PremisesUpdate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Premises:
    premises = ctx.premises
    before = _premises_snapshot(premises)
    updates = body.model_dump(exclude_unset=True)

    if "slug" in updates and updates["slug"] is not None and updates["slug"] != premises.slug:
        if ctx.role != "owner":
            raise Forbidden("owner_only", "Only the premises owner can change the slug")
        new_slug = validate_slug(updates["slug"])
        if await _has_any_publication(db, premises):
            raise Conflict("slug_locked", "Slug cannot be changed after publishing")
        if await _slug_exists(db, new_slug):
            raise Conflict("slug_taken", "Slug is already in use")
        premises.slug = new_slug
    updates.pop("slug", None)

    for field, value in updates.items():
        if field == "name" and isinstance(value, str):
            value = value.strip()
        setattr(premises, field, value)

    record_audit(
        db,
        premises_id=premises.id,
        actor=ctx.actor,
        action="premises.updated",
        entity_type="premises",
        entity_id=premises.id,
        before=before,
        after=_premises_snapshot(premises),
    )
    await db.commit()
    await db.refresh(premises)
    return premises


@premises_router.post("/{premises_id}/close", response_model=ClosePremisesResponse)
async def close_premises(
    body: ClosePremisesRequest,
    ctx: PremisesContext = Depends(require_owner),
    db: AsyncSession = Depends(get_db_session),
) -> ClosePremisesResponse:
    if body.confirm_slug != ctx.premises.slug:
        raise Unprocessable(
            "slug_mismatch",
            "Confirmation slug does not match this premises",
        )
    now = utc_now()
    prev_pub = ctx.premises.current_publication_id
    ctx.premises.closed_at = now
    ctx.premises.current_publication_id = None
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="premises.closed",
        entity_type="premises",
        entity_id=ctx.premises.id,
        before={"current_publication_id": str(prev_pub) if prev_pub else None},
        after={"closed_at": now.isoformat(), "current_publication_id": None},
    )
    await db.commit()
    return ClosePremisesResponse(closed_at=now)
