from functools import partial
from typing import Any

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.identity.dependencies import AuthenticatedUser, get_current_user
from src.premises.dependencies import PremisesContext, get_premises_context, require_owner
from src.premises.links import (
    NEW_SLUG_ATTEMPTS,
    change_slug,
    has_any_publication,
    move_slug_to_name,
    save_slug,
)
from src.premises.links import slug_exists as _slug_exists
from src.premises.models import Membership, Premises
from src.premises.schemas import (
    ClosePremisesRequest,
    ClosePremisesResponse,
    PremisesCreate,
    PremisesResponse,
    PremisesUpdate,
)
from src.premises.slugs import make_slug, new_slug, validate_slug
from src.shared.database import get_db_session
from src.shared.errors import Conflict, Forbidden, Unprocessable
from src.shared.models import utc_now

premises_router = APIRouter(prefix="/api/premises", tags=["premises"])


def _premises_snapshot(p: Premises) -> dict[str, Any]:
    return {
        "name": p.name,
        "owner_name": p.owner_name,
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
    chosen = validate_slug(body.slug) if body.slug is not None else None
    candidates = (
        [chosen] if chosen is not None else (new_slug(body.name) for _ in range(NEW_SLUG_ATTEMPTS))
    )

    premises: Premises | None = None
    for slug in candidates:
        if await _slug_exists(db, slug):
            continue
        candidate = Premises(
            slug=slug,
            name=body.name.strip(),
            owner_name=body.owner_name,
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
        if await save_slug(db, partial(db.add, candidate)):
            premises = candidate
            break
    if premises is None:
        # A chosen link is taken; five random codes all taken is next to
        # impossible (31^6 codes per name), but say so rather than loop.
        raise Conflict("slug_taken", "Slug is already in use")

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

    manual_slug_changed = (
        "slug" in updates and updates["slug"] is not None and updates["slug"] != premises.slug
    )
    if manual_slug_changed:
        if ctx.role != "owner":
            raise Forbidden("owner_only", "Only the premises owner can change the slug")
        chosen_slug = validate_slug(updates["slug"])
        if await _slug_exists(db, chosen_slug, premises.id):
            raise Conflict("slug_taken", "Slug is already in use")
        if not await change_slug(db, premises, chosen_slug):
            raise Conflict("slug_taken", "Slug is already in use")
    elif "name" in updates and isinstance(updates["name"], str):
        new_name = updates["name"].strip()
        # Once published, the link moves when the new name is published
        # (links.follow_published_name), so link and page always agree.
        if make_slug(new_name) != make_slug(premises.name) and not await has_any_publication(
            db, premises
        ):
            await move_slug_to_name(db, premises, new_name)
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


@premises_router.post("/{premises_id}/link-notice/dismiss", response_model=PremisesResponse)
async def dismiss_link_notice(
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Premises:
    premises = ctx.premises
    before_dismissed = (
        premises.link_notice_dismissed_at.isoformat()
        if premises.link_notice_dismissed_at is not None
        else None
    )
    now = utc_now()
    premises.link_notice_dismissed_at = now
    record_audit(
        db,
        premises_id=premises.id,
        actor=ctx.actor,
        action="premises.link_notice_dismissed",
        entity_type="premises",
        entity_id=premises.id,
        before={"link_notice_dismissed_at": before_dismissed},
        after={"link_notice_dismissed_at": now.isoformat()},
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
