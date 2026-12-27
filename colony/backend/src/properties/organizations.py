"""What a builder does: their properties and the people who manage them."""

from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import Gate
from src.identity.phone import normalize_in_phone
from src.identity.schemas import OrgRole
from src.properties.common import account_ids, flush_unique
from src.properties.models import Organization, OrganizationMember, Society, SocietyCounter
from src.properties.schemas import OrgMemberIn, SocietyIn
from src.requests.models import ServiceCategory
from src.shared.audit import record_audit
from src.shared.errors import Conflict, Forbidden, NotFound

CATEGORY_HOURS = {
    "Plumbing": 24,
    "Electrical": 24,
    "Carpentry": 72,
    "Cleaning": 24,
    "Lift": 12,
    "Security": 12,
    "Other": 48,
}


async def require_organization(
    db: AsyncSession, organization_id: UUID, user_id: UUID, *, owner: bool = True
) -> None:
    role = await db.scalar(
        select(OrganizationMember.role).where(
            OrganizationMember.organization_id == organization_id,
            OrganizationMember.user_id == user_id,
            OrganizationMember.status == "active",
        )
    )
    if role is None:
        raise NotFound("organization_not_found", "Organization not found")
    if owner and role != "owner":
        raise Forbidden("owner_only", "Only an owner can do this")


async def list_societies(db: AsyncSession, organization_id: UUID) -> list[Society]:
    return list(
        await db.scalars(
            select(Society)
            .where(Society.organization_id == organization_id)
            .order_by(Society.name, Society.id)
        )
    )


async def create_society(
    db: AsyncSession, organization_id: UUID, body: SocietyIn, actor_id: UUID
) -> Society:
    society = Society(organization_id=organization_id, **body.model_dump())
    db.add(society)
    await db.flush()
    db.add_all(
        SocietyCounter(society_id=society.id, name=n) for n in ("request", "bill", "receipt")
    )
    db.add(Gate(society_id=society.id, name="Main Gate"))
    db.add_all(
        ServiceCategory(society_id=society.id, name=name, target_hours=hours)
        for name, hours in CATEGORY_HOURS.items()
    )
    record_audit(
        db,
        action="society.created",
        entity_type="society",
        entity_id=society.id,
        actor_user_id=actor_id,
        society_id=society.id,
        organization_id=organization_id,
        details={"fields": sorted(body.model_dump(exclude_none=True))},
    )
    return society


async def list_members(db: AsyncSession, organization_id: UUID) -> list[OrganizationMember]:
    return list(
        await db.scalars(
            select(OrganizationMember)
            .where(
                OrganizationMember.organization_id == organization_id,
                OrganizationMember.status != "removed",
            )
            .order_by(OrganizationMember.created_at, OrganizationMember.id)
        )
    )


async def invite_member(
    db: AsyncSession, organization_id: UUID, phone: str, role: OrgRole
) -> OrganizationMember:
    phone = normalize_in_phone(phone)
    user_id = (await account_ids(db, [phone])).get(phone)
    member = OrganizationMember(
        organization_id=organization_id,
        phone=phone,
        role=role,
        user_id=user_id,
        status="active" if user_id else "invited",
    )
    db.add(member)
    await flush_unique(db, "already_added", "This person is already added")
    return member


async def add_member(
    db: AsyncSession, organization_id: UUID, body: OrgMemberIn, actor_id: UUID
) -> OrganizationMember:
    member = await invite_member(db, organization_id, body.phone, body.role)
    record_audit(
        db,
        action="organization_member.added",
        entity_type="organization_member",
        entity_id=member.id,
        actor_user_id=actor_id,
        organization_id=organization_id,
        details={"fields": ["phone", "role"]},
    )
    return member


async def remove_member(
    db: AsyncSession, organization_id: UUID, member_id: UUID, actor_id: UUID
) -> None:
    # Two owners removing each other must take turns.
    await db.get(Organization, organization_id, with_for_update=True)
    member = await db.scalar(
        select(OrganizationMember).where(
            OrganizationMember.organization_id == organization_id,
            OrganizationMember.id == member_id,
            OrganizationMember.status != "removed",
        )
    )
    if member is None:
        raise NotFound("member_not_found", "Member not found")
    if member.role == "owner" and member.status == "active":
        other = await db.scalar(
            select(OrganizationMember.id)
            .where(
                OrganizationMember.organization_id == organization_id,
                OrganizationMember.role == "owner",
                OrganizationMember.status == "active",
                OrganizationMember.id != member_id,
            )
            .limit(1)
        )
        if other is None:
            raise Conflict("last_owner", "Add another owner first")
    member.status = "removed"
    record_audit(
        db,
        action="organization_member.removed",
        entity_type="organization_member",
        entity_id=member.id,
        actor_user_id=actor_id,
        organization_id=organization_id,
        details={"fields": ["status"]},
    )
