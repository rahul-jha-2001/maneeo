import uuid

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.models import AuditEvent
from tests.conftest import auth_headers, create_premises


async def test_member_of_a_cannot_read_b(client: AsyncClient) -> None:
    owner_a = await auth_headers(client, "+919876510001")
    premises_a = await create_premises(client, owner_a, name="Pharmacy A")
    await client.post(
        f"/api/premises/{premises_a['id']}/members",
        headers=owner_a,
        json={"phone": "+919876510002", "role": "staff"},
    )
    staff_a = await auth_headers(client, "+919876510002")

    owner_b = await auth_headers(client, "+919876510003")
    premises_b = await create_premises(client, owner_b, name="Pharmacy B")

    r = await client.get(f"/api/premises/{premises_b['id']}", headers=staff_a)
    assert r.status_code == 404
    assert r.json()["error"]["code"] == "premises_not_found"


async def test_audit_written_for_premises_create(client: AsyncClient, db: AsyncSession) -> None:
    owner = await auth_headers(client, "+919876510004")
    premises = await create_premises(client, owner, name="Audited Pharmacy")

    rows = (
        (
            await db.execute(
                select(AuditEvent).where(
                    AuditEvent.premises_id == uuid.UUID(premises["id"]),
                    AuditEvent.action == "premises.created",
                )
            )
        )
        .scalars()
        .all()
    )
    assert len(rows) == 1
    assert rows[0].entity_type == "premises"
    assert rows[0].entity_id == uuid.UUID(premises["id"])
