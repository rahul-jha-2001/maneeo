import asyncio
import sys
from pathlib import Path
from uuid import UUID

from httpx import AsyncClient
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Society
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


async def test_create_society_with_its_first_admin(client: AsyncClient, db: AsyncSession) -> None:
    code, out, err = await _cli(
        *("create-society", "--name", "Blue Ridge"),
        *("--admin-name", "Asha", "--admin-phone", "98111 11111"),
    )
    assert code == 0, err
    society_id = UUID(out.strip())
    event = await db.scalar(select(AuditEvent).where(AuditEvent.entity_id == society_id))
    assert event is not None and event.action == "society.created"
    assert "9811111111" not in str(event.details)
    headers = await login(client, "+919811111111")
    assert (await client.get(f"/api/societies/{society_id}", headers=headers)).status_code == 200


async def test_create_society_refuses_a_bad_phone(db: AsyncSession) -> None:
    code, _, err = await _cli(
        "create-society", "--name", "X", "--admin-name", "Y", "--admin-phone", "123"
    )
    assert code != 0 and "Traceback" not in err
    assert await db.scalar(select(func.count()).select_from(Society)) == 0
