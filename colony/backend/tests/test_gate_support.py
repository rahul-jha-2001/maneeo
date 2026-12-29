"""A guard logged in on their own phone with an open shift, built through the API."""

import io
from collections.abc import Awaitable, Callable
from contextvars import ContextVar
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient, Response
from PIL import Image
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate import common, desk, entries, register, retention, shifts, views, visits
from src.shared.models import utc_now
from tests.world import Person, World, make_world


def ago(**delta: float) -> str:
    return (utc_now() - timedelta(**delta)).isoformat()


def later(**delta: float) -> str:
    return (utc_now() + timedelta(**delta)).isoformat()


def parse(value: str) -> datetime:
    return datetime.fromisoformat(value)


def small_photo() -> bytes:
    out = io.BytesIO()
    Image.new("RGB", (20, 20), color=(40, 90, 140)).save(out, format="PNG")
    return out.getvalue()


_SAMPLE_PHOTO = small_photo()


# The time the server believes it is, for one request; others running beside it keep theirs.
_server_time: ContextVar[datetime | None] = ContextVar("server_time", default=None)


def _utc_now() -> datetime:
    return _server_time.get() or utc_now()


gate_modules: tuple[Any, ...] = (common, desk, entries, register, retention, shifts, views, visits)
for module in gate_modules:
    module.utc_now = _utc_now


async def at_time[T](at: str | datetime | None, call: Callable[[], Awaitable[T]]) -> T:
    """Run an API call while the gate modules believe server time is ``at``."""
    when = parse(at) if isinstance(at, str) else at
    token = _server_time.set(when)
    try:
        return await call()
    finally:
        _server_time.reset(token)


@dataclass
class Guard:
    client: AsyncClient
    society_id: UUID
    user_id: UUID
    headers: dict[str, str]
    gate_id: str
    shift_id: str = ""

    @property
    def url(self) -> str:
        return f"/api/societies/{self.society_id}/gate"

    async def upload_photo(self, data: bytes | None = None) -> str:
        response = await self.client.post(
            f"/api/societies/{self.society_id}/files",
            params={"purpose": "visitor"},
            files={
                "file": ("visitor.png", data if data is not None else _SAMPLE_PHOTO, "image/png")
            },
            headers=self.headers,
        )
        assert response.status_code == 201, response.text
        return str(response.json()["id"])

    async def start_shift(
        self, gate_id: str | UUID | None = None, *, shift_id: str | UUID | None = None
    ) -> Response:
        chosen_id = str(shift_id or uuid4())
        response = await self.client.post(
            f"{self.url}/shifts",
            json={"id": chosen_id, "gate_id": str(gate_id or self.gate_id)},
            headers=self.headers,
        )
        if response.status_code == 201:
            self.shift_id = chosen_id
        return response

    async def end_shift(self, shift_id: str | UUID | None = None) -> Response:
        target = str(shift_id or self.shift_id)
        return await self.client.post(f"{self.url}/shifts/{target}/end", headers=self.headers)

    async def post_visit(
        self, *flats: UUID, at: str | None = None, photo: bool = True, **visit: Any
    ) -> Response:
        body: dict[str, Any] = {
            "id": str(visit.pop("visit_id", None) or uuid4()),
            "kind": "guest",
            "flat_ids": [str(f) for f in flats],
            "visitor_name": "Amit Kumar",
            **visit,
        }
        if photo and "photo_id" not in body and "gate_code_id" not in body:
            body["photo_id"] = await self.upload_photo()
        return await at_time(
            at, lambda: self.client.post(f"{self.url}/visits", json=body, headers=self.headers)
        )

    async def arrive(
        self, *flats: UUID, at: str | None = None, photo: bool = True, **visit: Any
    ) -> str:
        response = await self.post_visit(*flats, at=at, photo=photo, **visit)
        assert response.status_code == 201, response.text
        return str(response.json()["id"])

    async def ask_again(self, visit_id: str | UUID, *, at: str | None = None) -> Response:
        return await at_time(
            at,
            lambda: self.client.post(
                f"{self.url}/visits/{visit_id}/ask-again", headers=self.headers
            ),
        )

    async def phone_answer(
        self,
        visit_id: str | UUID,
        flat_id: str | UUID,
        decision: str = "approved",
        *,
        at: str | None = None,
    ) -> Response:
        when = at if at is not None else later(seconds=61)
        return await at_time(
            when,
            lambda: self.client.post(
                f"{self.url}/visits/{visit_id}/phone-answer",
                json={"flat_id": str(flat_id), "decision": decision},
                headers=self.headers,
            ),
        )

    async def enter(self, visit_id: str | UUID, *, at: str | None = None) -> Response:
        return await at_time(
            at,
            lambda: self.client.post(f"{self.url}/visits/{visit_id}/enter", headers=self.headers),
        )

    async def leave(self, visit_id: str | UUID, *, at: str | None = None) -> Response:
        return await at_time(
            at,
            lambda: self.client.post(f"{self.url}/visits/{visit_id}/leave", headers=self.headers),
        )

    async def turn_away(self, visit_id: str | UUID, *, at: str | None = None) -> Response:
        return await at_time(
            at,
            lambda: self.client.post(
                f"{self.url}/visits/{visit_id}/turn-away", headers=self.headers
            ),
        )

    async def visits(self, *, at: str | None = None) -> list[dict[str, Any]]:
        response = await at_time(
            at, lambda: self.client.get(f"{self.url}/visits", headers=self.headers)
        )
        assert response.status_code == 200, response.text
        result: list[dict[str, Any]] = response.json()
        return result

    async def desk(self) -> dict[str, Any]:
        response = await self.client.get(f"{self.url}/desk", headers=self.headers)
        assert response.status_code == 200, response.text
        result: dict[str, Any] = response.json()
        return result


async def ensure_gate(client: AsyncClient, world: World, gate_name: str = "Main Gate") -> str:
    admin = world.admin.headers
    gates = (await client.get(f"{world.url}/gates", headers=admin)).json()
    gate = next((g for g in gates if g["name"] == gate_name), None)
    if gate is None:
        created = await client.post(f"{world.url}/gates", json={"name": gate_name}, headers=admin)
        assert created.status_code == 201, created.text
        gate = created.json()
    return str(gate["id"])


async def login_guard(
    client: AsyncClient,
    world: World,
    person: Person | None = None,
    *,
    gate_name: str = "Main Gate",
    start_shift: bool = True,
) -> Guard:
    who = person or world.guard
    session = await client.post("/api/auth/session", headers=who.headers)
    assert session.status_code == 200, session.text
    gate_id = await ensure_gate(client, world, gate_name)
    guard = Guard(client, world.society_id, who.user_id, who.headers, gate_id)
    if start_shift:
        started = await guard.start_shift()
        assert started.status_code == 201, started.text
    return guard


async def make_gate(client: AsyncClient, db: AsyncSession) -> tuple[World, Guard]:
    world = await make_world(db)
    guard = await login_guard(client, world)
    return world, guard
