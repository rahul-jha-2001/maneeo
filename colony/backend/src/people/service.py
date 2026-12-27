"""A person's own page, the place every name in the app links to."""

from uuid import UUID

from sqlalchemy import case, or_, select, union_all
from sqlalchemy.ext.asyncio import AsyncSession

from src.attendance.service import person_month
from src.gate.models import GateCode
from src.identity.models import User
from src.identity.phone import normalize_in_phone
from src.people.schemas import (
    PersonGateCode,
    PersonHome,
    PersonOut,
    PersonPatch,
    PersonRequest,
    PersonRole,
)
from src.properties.access import Access
from src.properties.common import audit, flat_label, flush_unique
from src.properties.models import Block, Flat, FlatUser, SocietyRole
from src.properties.staff import may_manage
from src.requests.models import ServiceRequest
from src.shared.errors import Conflict, Forbidden, NotFound

REQUESTS_SHOWN = 20


async def _flats(db: AsyncSession, access: Access, user_id: UUID) -> list[PersonHome]:
    rows = await db.execute(
        select(FlatUser, Flat, Block.name)
        .join(Flat, Flat.id == FlatUser.flat_id)
        .outerjoin(Block, Block.id == Flat.block_id)
        .where(FlatUser.society_id == access.society.id, FlatUser.user_id == user_id)
        .order_by(FlatUser.ends_on.desc().nulls_first(), FlatUser.starts_on.desc(), FlatUser.id)
    )
    return [
        PersonHome.model_validate(
            {
                "flat_user_id": link.id,
                "flat_id": flat.id,
                "label": flat_label(block, flat.number),
                "relation": link.relation,
                "lives_here": link.lives_here,
                "pays_bills": link.pays_bills,
                "starts_on": link.starts_on,
                "ends_on": link.ends_on,
            }
        )
        for link, flat, block in rows
        if access.can_in("see_people", flat.block_id)
        or (link.status == "active" and flat.id in access.flat_ids)
    ]


async def _roles(db: AsyncSession, access: Access, user_id: UUID) -> list[PersonRole]:
    query = (
        select(SocietyRole, Block.name)
        .outerjoin(Block, Block.id == SocietyRole.block_id)
        .where(SocietyRole.society_id == access.society.id, SocietyRole.user_id == user_id)
        .order_by(SocietyRole.ends_on.desc().nulls_first(), SocietyRole.starts_on, SocietyRole.id)
    )
    if not access.can("staff"):
        query = query.where(SocietyRole.status == "active")
    return [
        PersonRole.model_validate(
            {
                "role_id": role.id,
                "role": role.role,
                "block": block,
                "starts_on": role.starts_on,
                "ends_on": role.ends_on,
            }
        )
        for role, block in await db.execute(query)
    ]


async def _requests(db: AsyncSession, access: Access, user_id: UUID) -> list[PersonRequest]:
    blocks = access.blocks_for("see_requests")
    if not (access.can("see_requests") or blocks):
        return []
    jobs = select(SocietyRole.id).where(
        SocietyRole.society_id == access.society.id, SocietyRole.user_id == user_id
    )
    assigned = ServiceRequest.assigned_to_role_id.in_(jobs)
    query = select(
        ServiceRequest.id,
        ServiceRequest.number,
        ServiceRequest.title,
        ServiceRequest.status,
        ServiceRequest.created_at,
        case((assigned, "assigned"), else_="raised").label("part"),
    ).where(
        ServiceRequest.society_id == access.society.id,
        or_(assigned, ServiceRequest.raised_by_user_id == user_id),
    )
    if not access.can("see_requests"):
        query = query.join(Flat, Flat.id == ServiceRequest.flat_id).where(Flat.block_id.in_(blocks))
    query = query.order_by(ServiceRequest.created_at.desc(), ServiceRequest.id)
    return [
        PersonRequest.model_validate(row, from_attributes=True)
        for row in await db.execute(query.limit(REQUESTS_SHOWN))
    ]


async def _is_only_here(db: AsyncSession, society_id: UUID, user_id: UUID) -> bool:
    links = union_all(
        *(
            select(model.society_id).where(model.user_id == user_id, model.society_id != society_id)
            for model in (FlatUser, SocietyRole, GateCode)
        )
    ).limit(1)
    return (await db.scalar(links)) is None


async def _may_edit(db: AsyncSession, access: Access, person: User) -> bool:
    """Once someone has logged in, their name and number are theirs. Before that a phone
    number decides who will be let in as them, so nobody may change it for a person with a
    role they could not have given, or who is also known in another society."""
    if person.has_joined or not person.is_active or not access.can("people"):
        return False
    roles = await db.scalars(
        select(SocietyRole.role).where(
            SocietyRole.society_id == access.society.id,
            SocietyRole.user_id == person.id,
            SocietyRole.status == "active",
        )
    )
    return all(may_manage(access, role) for role in roles) and await _is_only_here(
        db, access.society.id, person.id
    )


async def page(db: AsyncSession, access: Access, user_id: UUID) -> PersonOut:
    person = await db.get(User, user_id)
    flats = await _flats(db, access, user_id)
    roles = await _roles(db, access, user_id)
    gate_code = await db.scalar(
        select(GateCode).where(
            GateCode.society_id == access.society.id, GateCode.user_id == user_id
        )
    )
    office = access.can("people")
    if person is None or not (flats or roles or (office and gate_code)):
        raise NotFound("person_not_found", "Person not found")
    sees_phone = user_id == access.user.id or access.can("see_people") or bool(flats)
    return PersonOut(
        id=person.id,
        name=person.display_name,
        phone=person.phone if sees_phone else None,
        has_joined=person.has_joined,
        can_edit=await _may_edit(db, access, person),
        flats=flats,
        roles=roles,
        gate_code=PersonGateCode.model_validate(gate_code) if office and gate_code else None,
        requests=await _requests(db, access, user_id),
        attendance=await person_month(db, access, user_id),
    )


async def update(db: AsyncSession, access: Access, user_id: UUID, body: PersonPatch) -> PersonOut:
    await page(db, access, user_id)  # 404 unless they belong here
    person = await db.get_one(User, user_id, with_for_update=True, populate_existing=True)
    if not await _may_edit(db, access, person):
        if person.has_joined:
            raise Conflict("person_has_joined", "Only they can change their own name and number")
        raise Forbidden("not_allowed", "Your role does not allow this")
    if body.name is not None:
        person.display_name = body.name
    if body.phone is not None:
        person.phone = normalize_in_phone(body.phone)
    await flush_unique(db, "phone_taken", "Another person already has this phone number")
    audit(db, access, "person.updated", "user", user_id, fields=sorted(body.model_fields_set))
    await db.commit()
    return await page(db, access, user_id)
