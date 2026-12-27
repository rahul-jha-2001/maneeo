import asyncio
import sys
from pathlib import Path
from uuid import UUID

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Organization
from src.shared.models import AuditEvent
from tests.world import login


async def _cli(*args: str) -> tuple[int, str, str]:
    process = await asyncio.create_subprocess_exec(
        sys.executable,
        "-m",
        "src.admin.cli",
        *args,
        cwd=Path(__file__).parents[1],
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    out, err = await process.communicate()
    assert process.returncode is not None
    return process.returncode, out.decode(), err.decode()


async def test_create_organization_invites_its_first_owner(
    client: AsyncClient, db: AsyncSession
) -> None:
    code, out, err = await _cli(
        "create-organization", "--name", "Sharma Builders", "--owner-phone", "98111 11111"
    )
    assert code == 0, err
    organization_id = UUID(out.strip())
    event = await db.scalar(select(AuditEvent).where(AuditEvent.entity_id == organization_id))
    assert event is not None and event.action == "organization.created"
    assert "9811111111" not in str(event.details)

    headers = await login(client, "+919811111111")
    response = await client.post(
        f"/api/organizations/{organization_id}/societies", headers=headers, json={"name": "One"}
    )
    assert response.status_code == 201, response.text


async def test_create_organization_refuses_a_bad_phone(db: AsyncSession) -> None:
    code, _, err = await _cli("create-organization", "--name", "X", "--owner-phone", "123")
    assert code != 0 and "Traceback" not in err
    assert await db.scalar(select(func.count()).select_from(Organization)) == 0
