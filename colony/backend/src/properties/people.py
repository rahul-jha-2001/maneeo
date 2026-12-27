"""Everyone is a user from the day they are added, before they ever open the app.

A phone number names one person everywhere, so adding a number that is already known links
that person and keeps the name they have.
"""

from collections.abc import Mapping
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.identity.phone import normalize_in_phone


async def find_or_add_many(db: AsyncSession, names: Mapping[str, str]) -> dict[str, UUID]:
    """``names`` is keyed by normalized phone number, and so is the result."""
    if not names:
        return {}
    await db.execute(
        insert(User)
        .values([{"phone": phone, "display_name": name} for phone, name in names.items()])
        .on_conflict_do_nothing(index_elements=["phone"])
    )
    users = await db.scalars(select(User).where(User.phone.in_(names)))
    found: dict[str, UUID] = {}
    for user in users:
        assert user.phone is not None
        if not user.display_name:  # they logged in before anyone had added them
            user.display_name = names[user.phone]
        found[user.phone] = user.id
    return found


async def find_or_add(db: AsyncSession, name: str, phone: str | None) -> User:
    """Without a phone number it is always a new person."""
    if phone is None:
        user = User(display_name=name)
        db.add(user)
        await db.flush()
        return user
    phone = normalize_in_phone(phone)
    ids = await find_or_add_many(db, {phone: name})
    return await db.get_one(User, ids[phone])
