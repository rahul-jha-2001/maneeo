"""People who work for or run a property."""

import asyncio
from uuid import UUID

from pwdlib import PasswordHash
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.phone import normalize_in_phone
from src.properties.access import Access
from src.properties.common import account_ids, audit, flush_unique
from src.properties.models import Block, Membership, Society
from src.properties.schemas import MembershipIn
from src.shared.errors import Conflict, NotFound, Unprocessable

_pins = PasswordHash.recommended()


async def _hash_pin(pin: str) -> str:
    return await asyncio.to_thread(_pins.hash, pin)


async def list_memberships(db: AsyncSession, society_id: UUID) -> list[Membership]:
    return list(
        await db.scalars(
            select(Membership)
            .where(Membership.society_id == society_id, Membership.status != "removed")
            .order_by(Membership.role, Membership.name, Membership.id)
        )
    )


def _check_details(body: MembershipIn) -> None:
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


async def add_membership(db: AsyncSession, access: Access, body: MembershipIn) -> Membership:
    _check_details(body)
    society_id = access.society.id
    if body.block_id is not None:
        found = await db.scalar(
            select(Block.id).where(Block.society_id == society_id, Block.id == body.block_id)
        )
        if found is None:
            raise NotFound("block_not_found", "Block not found")
    phone = normalize_in_phone(body.phone) if body.phone else None
    user_id = (await account_ids(db, [phone])).get(phone) if phone else None
    membership = Membership(
        society_id=society_id,
        user_id=user_id,
        name=body.name,
        phone=phone,
        role=body.role,
        block_id=body.block_id,
        pin_hash=await _hash_pin(body.pin) if body.pin else None,
        status="active" if user_id or body.role == "guard" else "invited",
    )
    db.add(membership)
    await flush_unique(db, "already_added", "This person already has this role")
    fields = sorted(body.model_dump(exclude_none=True))
    audit(db, access, "membership.added", "membership", membership.id, fields=fields)
    return membership


async def _find(db: AsyncSession, society_id: UUID, membership_id: UUID) -> Membership:
    membership = await db.scalar(
        select(Membership)
        .where(
            Membership.society_id == society_id,
            Membership.id == membership_id,
            Membership.status != "removed",
        )
        .with_for_update()
    )
    if membership is None:
        raise NotFound("membership_not_found", "Staff member not found")
    return membership


async def remove_membership(db: AsyncSession, access: Access, membership_id: UUID) -> None:
    society_id = access.society.id
    # Two admins removing each other must take turns.
    await db.execute(select(Society.id).where(Society.id == society_id).with_for_update())
    membership = await _find(db, society_id, membership_id)
    if (
        access.society.organization_id is None
        and membership.role == "admin"
        and membership.status == "active"
    ):
        other = await db.scalar(
            select(Membership.id)
            .where(
                Membership.society_id == society_id,
                Membership.role == "admin",
                Membership.status == "active",
                Membership.id != membership_id,
            )
            .limit(1)
        )
        if other is None:
            raise Conflict("last_admin", "Add another admin first")
    membership.status = "removed"
    membership.pin_hash = None
    audit(db, access, "membership.removed", "membership", membership.id, fields=["status"])


async def set_guard_pin(db: AsyncSession, access: Access, membership_id: UUID, pin: str) -> None:
    pin_hash = await _hash_pin(pin)
    membership = await _find(db, access.society.id, membership_id)
    if membership.role != "guard":
        raise Unprocessable("not_a_guard", "Only a guard has a PIN")
    membership.pin_hash = pin_hash
    membership.pin_failures = 0
    membership.pin_locked_until = None
    audit(db, access, "membership.pin_set", "membership", membership.id, fields=["pin"])
