import uuid

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.admin.cli import run_cli
from src.audit.models import AuditEvent
from tests.conftest import auth_headers, create_premises
from tests.test_publish import _setup_publishable_premises


async def test_cli_suspend_then_public_410_and_audit_row(
    client: AsyncClient, db: AsyncSession
) -> None:
    headers, premises, _ = await _setup_publishable_premises(
        client, "+919876620001", slug="cli-shop"
    )
    pid = premises["id"]

    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201
    assert (await client.get("/api/public/p/cli-shop")).status_code == 200

    code, out = await run_cli(
        ["suspend", "--slug", "cli-shop", "--reason", "FSDA order", "--admin", "rahul"]
    )
    assert code == 0, out

    pub_after = await client.get("/api/public/p/cli-shop")
    assert pub_after.status_code == 410
    assert pub_after.json()["error"]["code"] == "page_unavailable"

    rows = (
        (
            await db.execute(
                select(AuditEvent).where(
                    AuditEvent.premises_id == uuid.UUID(pid),
                    AuditEvent.action == "premises.suspended",
                )
            )
        )
        .scalars()
        .all()
    )
    assert len(rows) == 1
    assert rows[0].actor == "admin:rahul"

    # Unsuspend restores public page
    code2, out2 = await run_cli(["unsuspend", "--slug", "cli-shop", "--admin", "rahul"])
    assert code2 == 0, out2
    assert (await client.get("/api/public/p/cli-shop")).status_code == 200


async def test_cli_find_by_phone_normalises(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876620002")
    premises = await create_premises(client, headers, name="Findable Meds", slug="findable-meds")

    code, out = await run_cli(["find", "--phone", "98766 20002"])
    assert code == 0, out
    assert premises["id"] in out
    assert "Findable Meds" in out
    assert "+919876620002" in out
