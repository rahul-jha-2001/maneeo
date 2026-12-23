"""A pharmacy's page link (slug): checking, saving and moving it.

The link follows the pharmacy's name. For a pharmacy that has never been
published nobody has the link yet, so it moves as soon as the name is saved.
Once published, it moves only when the new name is published, so the link
and the page it opens always show the same name (see follow_published_name).
An old link is kept as an alias and keeps opening the page."""

from collections.abc import Callable
from itertools import chain
from uuid import UUID

from sqlalchemy import delete, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.premises.models import Premises, PremisesSlugAlias
from src.premises.slugs import make_slug, new_slug, rename_slug
from src.shared.errors import Conflict
from src.shared.models import utc_now

NEW_SLUG_ATTEMPTS = 5


async def slug_exists(db: AsyncSession, slug: str, exclude_premises_id: UUID | None = None) -> bool:
    premises_stmt = select(Premises.id).where(Premises.slug == slug)
    alias_stmt = select(PremisesSlugAlias.id).where(PremisesSlugAlias.slug == slug)
    if exclude_premises_id is not None:
        premises_stmt = premises_stmt.where(Premises.id != exclude_premises_id)
        alias_stmt = alias_stmt.where(PremisesSlugAlias.premises_id != exclude_premises_id)
    if (await db.execute(premises_stmt)).scalar_one_or_none() is not None:
        return True
    return (await db.execute(alias_stmt)).scalar_one_or_none() is not None


def _is_slug_clash(err: IntegrityError) -> bool:
    diag = getattr(err.orig, "diag", None)
    return getattr(diag, "constraint_name", None) in {
        "uq_premises_slug",
        "uq_premises_slug_aliases_slug",
    }


async def save_slug(db: AsyncSession, apply: Callable[[], None]) -> bool:
    """Run apply (which adds or changes a shop's link) and flush, inside a
    savepoint. False if another shop took the same link between the
    existence check and this save; other errors propagate. apply must run
    inside the savepoint: starting one flushes pending changes first, so a
    change made before it would fail outside the savepoint."""
    try:
        async with db.begin_nested():
            apply()
            await db.flush()
    except IntegrityError as err:
        if not _is_slug_clash(err):
            raise
        return False
    return True


async def has_any_publication(db: AsyncSession, premises: Premises) -> bool:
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


async def change_slug(db: AsyncSession, premises: Premises, next_slug: str) -> bool:
    """Save a new slug for premises, reclaiming any matching own alias and
    storing the old slug as an alias if the premises has ever been published."""
    old_slug = premises.slug

    def apply() -> None:
        premises.slug = next_slug

    if not await save_slug(db, apply):
        premises.slug = old_slug
        return False

    await db.execute(
        delete(PremisesSlugAlias).where(
            PremisesSlugAlias.premises_id == premises.id,
            PremisesSlugAlias.slug == next_slug,
        )
    )
    if await has_any_publication(db, premises) and old_slug != next_slug:
        db.add(PremisesSlugAlias(premises_id=premises.id, slug=old_slug))
        premises.link_changed_at = utc_now()
    return True


async def move_slug_to_name(db: AsyncSession, premises: Premises, name: str) -> None:
    """Point the premises' link at name, keeping its code when it has one.
    Raises Conflict if every candidate link is taken."""
    preferred = rename_slug(name, premises.slug)
    candidates = chain([preferred], (new_slug(name) for _ in range(NEW_SLUG_ATTEMPTS)))
    for candidate in candidates:
        if candidate == premises.slug:
            return
        if await slug_exists(db, candidate, premises.id):
            continue
        if await change_slug(db, premises, candidate):
            return
    raise Conflict("slug_taken", "Slug is already in use")


async def last_published_name(db: AsyncSession, premises_id: UUID) -> str | None:
    """The name in the premises' most recent publication, or None if it has
    never been published."""
    snapshot = (
        await db.execute(
            text(
                "SELECT snapshot FROM pharma.publications WHERE premises_id = :pid "
                "ORDER BY sequence DESC LIMIT 1"
            ),
            {"pid": premises_id},
        )
    ).scalar_one_or_none()
    if not isinstance(snapshot, dict):
        return None
    name = (snapshot.get("premises") or {}).get("name")
    return name if isinstance(name, str) else None


async def follow_published_name(db: AsyncSession, premises: Premises) -> None:
    """At publish time: if the name being published reads differently from
    the last published one, move the link to the new name."""
    published = await last_published_name(db, premises.id)
    if published is not None and make_slug(published) != make_slug(premises.name):
        await move_slug_to_name(db, premises, premises.name)
