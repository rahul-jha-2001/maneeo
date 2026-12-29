from datetime import UTC, datetime

from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from src.notifications.models import Notification
from tests.test_gate_support import make_gate


async def test_rows_with_the_same_time_are_never_skipped(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, guard = await make_gate(client, db)
    now = datetime.now(UTC)
    visits = {await guard.arrive(world.a101, at=now.isoformat()) for _ in range(3)}
    for n in range(3):
        db.add(
            Notification(
                user_id=world.owner.user_id,
                society_id=world.society_id,
                kind="test_only",
                title=str(n),
                body="b",
                created_at=now,
            )
        )
    await db.commit()

    async def read_all(url: str, headers: dict[str, str]) -> list[dict[str, object]]:
        items: list[dict[str, object]] = []
        params: dict[str, str | int] = {"limit": 1}
        for _ in range(20):
            page = (await client.get(url, params=params, headers=headers)).json()
            items += page["items"]
            if page["next_before"] is None:
                return items
            params["before"] = page["next_before"]
        raise AssertionError("the pages never end")

    for url, headers in (
        (f"{world.url}/visits", world.owner.headers),
        (f"{world.url}/register", world.admin.headers),
    ):
        rows = await read_all(url, headers)
        assert len({row["arrived_at"] for row in rows}) == 1
        ids = [row["id"] for row in rows]
        assert len(ids) == 3 and set(ids) == visits
    mine = await read_all("/api/me/notifications", world.owner.headers)
    assert sorted(str(n["title"]) for n in mine if n["kind"] == "test_only") == ["0", "1", "2"]


async def test_a_page_mark_the_server_did_not_make_is_refused(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, _ = await make_gate(client, db)
    for bad in ("", "yesterday", "2026-01-01T00:00:00Z", f"2026-01-01_{world.a101}"):
        response = await client.get(
            f"{world.url}/visits", params={"before": bad}, headers=world.owner.headers
        )
        assert response.status_code == 422, bad
