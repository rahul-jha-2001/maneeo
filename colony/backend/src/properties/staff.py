"""People who work for or run a society."""

import asyncio
from uuid import UUID

from pwdlib import PasswordHash
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.access import Access, Permission, not_allowed
from src.properties.common import audit, flush_unique, society_today
from src.properties.models import Block, Society, SocietyRole
from src.properties.people import find_or_add
from src.properties.schemas import SocietyRoleIn, SocietyRoleOut
from src.shared.errors import Conflict, NotFound, Unprocessable

_pins = PasswordHash.recommended()


def may_manage(access: Access, role: str) -> bool:
    """Whoever may add workers and guards may not give out more than that."""
    needed: Permission = "staff" if role in ("worker", "guard") else "admins"
    return access.can(needed)


async def _hash_pin(pin: str) -> str:
    return await asyncio.to_thread(_pins.hash, pin)


async def list_society_roles(db: AsyncSession, society_id: UUID) -> list[SocietyRoleOut]:
    rows = await db.execute(
        select(SocietyRole, User)
        .join(User, User.id == SocietyRole.user_id)
        .where(SocietyRole.society_id == society_id, SocietyRole.status == "active")
        .order_by(SocietyRole.role, User.display_name, SocietyRole.id)
    )
    return [SocietyRoleOut.of(row.SocietyRole, row.User) for row in rows]


def _check_details(body: SocietyRoleIn) -> None:
    if body.role == "secretary" and body.block_id is None:
        raise Unprocessable("block_required", "Choose the secretary's block")
    if body.role != "secretary" and body.block_id is not None:
        raise Unprocessable("block_not_allowed", "Only a secretary has a block")
    if body.role == "guard" and body.pin is None:
        raise Unprocessable("pin_required", "A guard needs a PIN")
    if body.role != "guard" and body.pin is not None:
        raise Unprocessable("pin_not_allowed", "Only a guard has a PIN")
    if body.role != "guard" and body.phone is None:
        raise Unprocessable("phone_required", "A phone number is needed")


async def add_society_role(db: AsyncSession, access: Access, body: SocietyRoleIn) -> SocietyRoleOut:
    if not may_manage(access, body.role):
        raise not_allowed()
    _check_details(body)
    society_id = access.society.id
    if body.block_id is not None:
        found = await db.scalar(
            select(Block.id).where(Block.society_id == society_id, Block.id == body.block_id)
        )
        if found is None:
            raise NotFound("block_not_found", "Block not found")
    person = await find_or_add(db, body.name, body.phone)
    society_role = SocietyRole(
        society_id=society_id,
        user_id=person.id,
        role=body.role,
        block_id=body.block_id,
        pin_hash=await _hash_pin(body.pin) if body.pin else None,
        starts_on=society_today(access.society),
    )
    db.add(society_role)
    await flush_unique(db, "already_added", "This person already has this role")
    fields = sorted(body.model_dump(exclude_none=True))
    audit(db, access, "society_role.added", "society_role", society_role.id, fields=fields)
    return SocietyRoleOut.of(society_role, person)


async def _find(db: AsyncSession, access: Access, role_id: UUID) -> SocietyRole:
    society_role = await db.scalar(
        select(SocietyRole)
        .where(
            SocietyRole.society_id == access.society.id,
            SocietyRole.id == role_id,
            SocietyRole.status == "active",
        )
        .with_for_update()
    )
    if society_role is None:
        raise NotFound("society_role_not_found", "Staff member not found")
    if not may_manage(access, society_role.role):
        raise not_allowed()
    return society_role


async def societies_without(
    db: AsyncSession, society_ids: set[UUID], leaving_user_id: UUID
) -> set[UUID]:
    """Those with no other admin who can log in. The caller holds the societies' row locks."""
    others = await db.scalars(
        select(SocietyRole.society_id)
        .join(User, User.id == SocietyRole.user_id)
        .where(
            SocietyRole.society_id.in_(society_ids),
            SocietyRole.role == "admin",
            SocietyRole.status == "active",
            SocietyRole.user_id != leaving_user_id,
            User.has_joined,
            User.is_active,
        )
    )
    return society_ids - set(others)


async def remove_society_role(db: AsyncSession, access: Access, role_id: UUID) -> None:
    society_id = access.society.id
    # Two admins removing each other must take turns.
    await db.execute(select(Society.id).where(Society.id == society_id).with_for_update())
    society_role = await _find(db, access, role_id)
    if society_role.role == "admin" and await societies_without(
        db, {society_id}, society_role.user_id
    ):
        raise Conflict("last_admin", "Add another admin first")
    society_role.status = "ended"
    society_role.ends_on = max(society_today(access.society), society_role.starts_on)
    society_role.pin_hash = None
    audit(db, access, "society_role.removed", "society_role", society_role.id, fields=["status"])


async def set_guard_pin(db: AsyncSession, access: Access, role_id: UUID, pin: str) -> None:
    pin_hash = await _hash_pin(pin)
    society_role = await _find(db, access, role_id)
    if society_role.role != "guard":
        raise Unprocessable("not_a_guard", "Only a guard has a PIN")
    society_role.pin_hash = pin_hash
    society_role.pin_failures = 0
    society_role.pin_locked_until = None
    audit(db, access, "society_role.pin_set", "society_role", society_role.id, fields=["pin"])
