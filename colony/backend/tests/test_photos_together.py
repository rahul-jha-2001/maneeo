"""Photos through the real file store, from the routes that use them."""

import io
from collections.abc import Iterator
from pathlib import Path
from uuid import UUID, uuid4

import pytest
from httpx import AsyncClient
from PIL import Image
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.files.storage import LocalStorage, set_storage
from src.gate.retention import purge_old_visits
from src.properties.models import Society
from src.shared.database import async_session_factory, engine
from src.shared.runner import JobRunner, load_handlers
from tests.test_gate_support import ago, make_gate


@pytest.fixture(autouse=True)
def folder(tmp_path: Path) -> Iterator[Path]:
    set_storage(LocalStorage(tmp_path, base_url="http://test", signing_key="k"))
    yield tmp_path
    set_storage(None)


def photo() -> dict[str, tuple[str, bytes, str]]:
    out = io.BytesIO()
    Image.new("RGB", (40, 30)).save(out, format="PNG")
    return {"file": ("v.png", out.getvalue(), "image/png")}


async def test_visitor_photo_is_shown_then_really_deleted(
    client: AsyncClient, db: AsyncSession, folder: Path
) -> None:
    world, guard = await make_gate(client, db)
    files_url = f"{world.url}/files"
    bad = await client.post(
        files_url,
        params={"purpose": "visitor"},
        files={"file": ("v.jpg", b"not a photo", "image/jpeg")},
        headers=guard.headers,
    )
    assert bad.status_code == 415
    uploaded = await client.post(
        files_url, params={"purpose": "visitor"}, files=photo(), headers=guard.headers
    )
    assert uploaded.status_code == 201, uploaded.text
    visit = await guard.arrive(world.a101, photo_id=uploaded.json()["id"], at=ago(days=10))

    seen = await client.get(f"{world.url}/visits/{visit}", headers=world.owner.headers)
    link = seen.json()["photo"]["url"]
    assert (await client.get(link)).headers["content-type"] == "image/jpeg"

    await db.execute(
        update(Society).where(Society.id == world.society_id).values(gate_retention_days=7)
    )
    await db.commit()
    await purge_old_visits(db)
    load_handlers()
    runner = JobRunner(engine, async_session_factory)
    while await runner.run_next():
        pass
    assert (await client.get(link)).status_code == 404
    assert not [p for p in folder.rglob("*") if p.is_file()]


async def test_request_photo_belongs_to_whoever_sent_it(
    client: AsyncClient, db: AsyncSession
) -> None:
    world, _ = await make_gate(client, db)
    category = await client.post(
        f"{world.url}/categories",
        json={"name": "Plumbing", "target_hours": 24},
        headers=world.admin.headers,
    )
    assert category.status_code == 201, category.text
    sent = await client.post(
        f"{world.url}/files",
        params={"purpose": "request"},
        files=photo(),
        headers=world.owner.headers,
    )
    assert sent.status_code == 201, sent.text
    body = {
        "flat_id": None,
        "location_note": "Lobby",
        "category_id": category.json()["id"],
        "title": "Tap is leaking",
        "photo_ids": [str(UUID(sent.json()["id"]))],
    }
    stolen = await client.post(
        f"{world.url}/requests", json=body | {"id": str(uuid4())}, headers=world.neighbour.headers
    )
    assert stolen.status_code == 422, stolen.text
    raised = await client.post(
        f"{world.url}/requests", json=body | {"id": str(uuid4())}, headers=world.owner.headers
    )
    assert raised.status_code == 201, raised.text
    detail = await client.get(
        f"{world.url}/requests/{raised.json()['id']}", headers=world.admin.headers
    )
    photos = [p for e in detail.json()["timeline"] for p in e["photos"]]
    assert len(photos) == 1 and (await client.get(photos[0]["url"])).status_code == 200
