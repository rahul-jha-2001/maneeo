"""A small ready-made society, written straight to the database.

Use it in every module's tests so they do not depend on another module's routes.
"""

from dataclasses import dataclass
from datetime import date
from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.properties.models import (
    Block,
    Flat,
    FlatUser,
    Society,
    SocietyRole,
)

STARTED = date(2026, 1, 1)


@dataclass
class Person:
    user_id: UUID
    phone: str
    link_id: UUID  # of the society_role or flat_user

    @property
    def headers(self) -> dict[str, str]:
        uid = self.phone.removeprefix("+")
        return {"Authorization": f"Bearer fake-token:{uid}:{self.phone}"}


@dataclass
class World:
    society_id: UUID
    block_a: UUID
    block_b: UUID
    a101: UUID  # owner lives here
    a102: UUID  # owner rents it out to the tenant
    b201: UUID
    admin: Person
    manager: Person
    secretary: Person  # of block A
    worker: Person
    guard_role_id: UUID  # never logged in, and no PIN yet
    owner: Person  # A-101
    landlord: Person  # A-102, lives elsewhere
    tenant: Person  # A-102
    neighbour: Person  # B-201

    @property
    def url(self) -> str:
        return f"/api/societies/{self.society_id}"


async def make_world(db: AsyncSession, prefix: str = "90000000") -> World:
    """``prefix`` (8 digits) keeps phone numbers apart when a test needs two societies."""
    count = 0

    def add_user(name: str) -> User:
        nonlocal count
        count += 1
        phone = f"+91{prefix}{count:02d}"
        user = User(
            id=uuid4(), firebase_uid=phone.removeprefix("+"), phone=phone, display_name=name
        )
        db.add(user)
        return user

    society = Society(id=uuid4(), name="Green Park")
    db.add(society)
    await db.flush()
    block_a = Block(id=uuid4(), society_id=society.id, name="A", sort_order=1)
    block_b = Block(id=uuid4(), society_id=society.id, name="B", sort_order=2)
    db.add_all([block_a, block_b])
    await db.flush()
    a101, a102, b201 = (
        Flat(id=uuid4(), society_id=society.id, block_id=block.id, number=number)
        for block, number in ((block_a, "101"), (block_a, "102"), (block_b, "201"))
    )
    db.add_all([a101, a102, b201])
    await db.flush()

    async def staff(name: str, role: str, block_id: UUID | None = None) -> Person:
        user = add_user(name)
        await db.flush()
        row = SocietyRole(
            id=uuid4(),
            society_id=society.id,
            user_id=user.id,
            role=role,
            block_id=block_id,
            starts_on=STARTED,
        )
        db.add(row)
        return Person(user.id, user.phone or "", row.id)

    async def resident(name: str, flat: Flat, relation: str, **extra: Any) -> Person:
        user = add_user(name)
        await db.flush()
        values: dict[str, Any] = {
            "lives_here": True,
            "approves_visitors": True,
            "sees_bills": True,
            "pays_bills": relation == "owner",
            **extra,
        }
        row = FlatUser(
            id=uuid4(),
            society_id=society.id,
            flat_id=flat.id,
            user_id=user.id,
            relation=relation,
            starts_on=STARTED,
            **values,
        )
        db.add(row)
        return Person(user.id, user.phone or "", row.id)

    guard_user = User(id=uuid4(), display_name="Ramesh")
    db.add(guard_user)
    await db.flush()
    guard = SocietyRole(
        id=uuid4(),
        society_id=society.id,
        user_id=guard_user.id,
        role="guard",
        starts_on=STARTED,
    )
    db.add(guard)
    world = World(
        society_id=society.id,
        block_a=block_a.id,
        block_b=block_b.id,
        a101=a101.id,
        a102=a102.id,
        b201=b201.id,
        admin=await staff("Asha Admin", "admin"),
        manager=await staff("Mohan Manager", "manager"),
        secretary=await staff("Sunita Secretary", "secretary", block_a.id),
        worker=await staff("Prakash Plumber", "worker"),
        guard_role_id=guard.id,
        owner=await resident("Omkar Owner", a101, "owner"),
        landlord=await resident(
            "Lata Landlord", a102, "owner", lives_here=False, approves_visitors=False
        ),
        tenant=await resident("Tarun Tenant", a102, "tenant", sees_bills=False),
        neighbour=await resident("Neha Neighbour", b201, "owner"),
    )
    await db.commit()
    return world


async def login(client: AsyncClient, phone: str) -> dict[str, str]:
    """Log in with a phone number that has no account yet; returns its headers."""
    headers = {"Authorization": f"Bearer fake-token:{phone.removeprefix('+')}:{phone}"}
    response = await client.post("/api/auth/session", headers=headers)
    assert response.status_code == 200, response.text
    return headers
