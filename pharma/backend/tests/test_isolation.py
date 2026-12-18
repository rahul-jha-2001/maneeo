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


async def test_member_of_a_cannot_access_b_licences_and_pharmacists(
    client: AsyncClient,
) -> None:
    owner_a = await auth_headers(client, "+919876510011")
    await create_premises(client, owner_a, name="Iso Pharmacy A")

    owner_b = await auth_headers(client, "+919876510012")
    premises_b = await create_premises(client, owner_b, name="Iso Pharmacy B")
    pb = premises_b["id"]

    lic = await client.post(
        f"/api/premises/{pb}/licences",
        headers=owner_b,
        json={
            "licence_type": "form_20",
            "number": "RLF20UP1001",
            "holder_name": "B Owner",
        },
    )
    assert lic.status_code == 201
    lic_id = lic.json()["id"]

    pharm = await client.post(
        f"/api/premises/{pb}/pharmacists",
        headers=owner_b,
        json={
            "name": "B Pharm",
            "registration_number": "UPPC-B1",
        },
    )
    assert pharm.status_code == 201
    pharm_id = pharm.json()["id"]

    assert (await client.get(f"/api/premises/{pb}/licences", headers=owner_a)).status_code == 404
    assert (
        await client.get(f"/api/premises/{pb}/licences/{lic_id}", headers=owner_a)
    ).status_code == 404
    assert (
        await client.delete(f"/api/premises/{pb}/licences/{lic_id}", headers=owner_a)
    ).status_code == 404
    assert (await client.get(f"/api/premises/{pb}/pharmacists", headers=owner_a)).status_code == 404
    assert (
        await client.get(f"/api/premises/{pb}/pharmacists/{pharm_id}", headers=owner_a)
    ).status_code == 404
    assert (
        await client.delete(f"/api/premises/{pb}/pharmacists/{pharm_id}", headers=owner_a)
    ).status_code == 404
    assert (await client.get(f"/api/premises/{pb}/readiness", headers=owner_a)).status_code == 404
    assert (
        await client.get(f"/api/premises/{pb}/publication/preview", headers=owner_a)
    ).status_code == 404
    assert (
        await client.get(f"/api/premises/{pb}/publications", headers=owner_a)
    ).status_code == 404
