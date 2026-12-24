from datetime import datetime, timedelta
from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, Response
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import undefer

from src.files.models import StoredFile
from src.premises.models import Premises, PremisesSlugAlias
from src.publishing.models import Publication
from src.publishing.rules.registry import NoRuleError, rule_by_id
from src.shared.database import get_db_session
from src.shared.errors import Gone, NotFound
from src.shared.models import utc_now

public_router = APIRouter(prefix="/api/public", tags=["public"])

# Phones keep a public page or file for a minute; shared caches (the nginx
# in front) keep it for five. After a publish, visitors see the new version
# within about six minutes at worst.
PUBLIC_CACHE_HEADER = "public, max-age=60, s-maxage=300"


class PublicPageResponse(BaseModel):
    slug: str
    published_at: datetime
    stock_verified_at: datetime | None
    is_stale: bool
    snapshot: dict[str, Any]


@public_router.get("/p/{slug}", response_model=PublicPageResponse)
async def get_public_page(
    slug: str,
    response: Response,
    db: AsyncSession = Depends(get_db_session),
) -> PublicPageResponse:
    premises = (
        await db.execute(select(Premises).where(Premises.slug == slug))
    ).scalar_one_or_none()
    if premises is None:
        premises = (
            await db.execute(
                select(Premises)
                .join(PremisesSlugAlias, PremisesSlugAlias.premises_id == Premises.id)
                .where(PremisesSlugAlias.slug == slug)
            )
        ).scalar_one_or_none()
    if premises is None:
        raise NotFound("page_not_found", "Disclosure page not found")

    if premises.suspended_at is not None or premises.closed_at is not None:
        raise Gone("page_unavailable", "This pharmacy disclosure page is unavailable")

    if premises.current_publication_id is None:
        raise NotFound("page_not_found", "Disclosure page not found")

    pub = (
        await db.execute(
            select(Publication).where(
                Publication.id == premises.current_publication_id,
                Publication.premises_id == premises.id,
            )
        )
    ).scalar_one_or_none()
    if pub is None:
        raise NotFound("page_not_found", "Disclosure page not found")

    stale_days = 7
    try:
        stale_days = rule_by_id(pub.rule_id).stale_after_days
    except NoRuleError:
        pass

    is_stale = pub.stock_verified_at is None or (
        utc_now() - pub.stock_verified_at > timedelta(days=stale_days)
    )

    response.headers["Cache-Control"] = PUBLIC_CACHE_HEADER
    return PublicPageResponse(
        slug=premises.slug,
        published_at=pub.published_at,
        stock_verified_at=pub.stock_verified_at,
        is_stale=is_stale,
        snapshot=pub.snapshot,
    )


@public_router.get("/files/{file_id}")
async def get_public_file(
    file_id: UUID,
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    stmt = (
        select(StoredFile)
        .options(undefer(StoredFile.content))
        .join(Premises, Premises.id == StoredFile.premises_id)
        .where(
            StoredFile.id == file_id,
            StoredFile.is_public.is_(True),
            StoredFile.publication_id.is_not(None),
            Premises.current_publication_id == StoredFile.publication_id,
            Premises.suspended_at.is_(None),
            Premises.closed_at.is_(None),
        )
    )
    stored = (await db.execute(stmt)).scalar_one_or_none()
    if stored is None:
        raise NotFound("file_not_found", "File not found")
    return Response(
        content=stored.content,
        media_type=stored.content_type,
        headers={"Cache-Control": PUBLIC_CACHE_HEADER},
    )
