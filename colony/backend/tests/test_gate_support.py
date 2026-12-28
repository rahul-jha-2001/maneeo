"""A gate with an enrolled phone and a guard on shift, built through the API."""

from contextvars import ContextVar
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any
from uuid import UUID, uuid4

from httpx import AsyncClient
from pwdlib import PasswordHash
from sqlalchemy import update
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate import devices, sync, visits
from src.properties.models import SocietyRole
from src.shared.models import utc_now
from tests.world import World, make_world

PIN = "482915"


def ago(**delta: float) -> str:
    return (utc_now() - timedelta(**delta)).isoformat()


def later(**delta: float) -> str:
    return (utc_now() + timedelta(**delta)).isoformat()


def parse(value: str) -> datetime:
    return datetime.fromisoformat(value)


# The time the server believes it is, for one request; others running beside it keep theirs.
_server_time: ContextVar[datetime | None] = ContextVar("server_time", default=None)


def _utc_now() -> datetime:
    return _server_time.get() or utc_now()


gate_modules: tuple[Any, ...] = (sync, visits, devices)
for module in gate_modules:
    module.utc_now = _utc_now


@dataclass
class Phone:
    client: AsyncClient
    headers: dict[str, str]
    device_id: str
    gate_id: str
    shift_id: str = ""

    def event(self, kind: str, visit_id: str, **extra: Any) -> dict[str, Any]:
        # A phone call counts only after the app had its minute.
        if kind in ("approved", "refused", "no_response"):
            extra = {"at": later(seconds=61), **extra}
        return {
            "id": str(uuid4()),
            "shift_id": self.shift_id,
            "visit_id": visit_id,
            "kind": kind,
            **extra,
        }

    def arrival(
        self, *flats: UUID, at: str | None = None, visit_id: str | None = None, **visit: Any
    ) -> dict[str, Any]:
        details = {
            "kind": "guest",
            "flat_ids": [str(f) for f in flats],
            "visitor_name": "Amit Kumar",
            **visit,
        }
        event = self.event("arrived", visit_id or str(uuid4()), visit=details)
        if at:
            event["at"] = at
        return event

    async def sync(self, *events: dict[str, Any]) -> list[dict[str, Any]]:
        """``at`` is for tests only: the server believes it is that time for the event."""
        results: list[dict[str, Any]] = []
        for event in events:
            sent = {k: v for k, v in event.items() if k != "at"}
            token = _server_time.set(parse(event["at"]) if "at" in event else None)
            response = await self.client.post(
                "/api/gate/sync", json={"events": [sent]}, headers=self.headers
            )
            _server_time.reset(token)
            assert response.status_code == 200, response.text
            results += response.json()["results"]
        return results

    async def save(self, *events: dict[str, Any]) -> None:
        results = await self.sync(*events)
        assert [r["status"] for r in results] == ["saved"] * len(events), results

    async def arrive(self, *flats: UUID, **extra: Any) -> str:
        event = self.arrival(*flats, **extra)
        await self.save(event)
        return str(event["visit_id"])

    async def start_shift(self, role_id: UUID, pin: str = PIN, **extra: Any) -> dict[str, Any]:
        body = {
            "id": str(uuid4()),
            "role_id": str(role_id),
            "pin": pin,
            **extra,
        }
        response = await self.client.post("/api/gate/shifts", json=body, headers=self.headers)
        if response.status_code == 201:
            self.shift_id = body["id"]
        return {"status": response.status_code, **response.json()}

    async def visits(self) -> list[dict[str, Any]]:
        response = await self.client.get("/api/gate/visits", headers=self.headers)
        assert response.status_code == 200, response.text
        result: list[dict[str, Any]] = response.json()
        return result


async def set_pin(db: AsyncSession, role_id: UUID, pin: str = PIN) -> None:
    await db.execute(
        update(SocietyRole)
        .where(SocietyRole.id == role_id)
        .values(pin_hash=PasswordHash.recommended().hash(pin))
    )
    await db.commit()


async def new_phone(client: AsyncClient, world: World, gate_name: str = "Main Gate") -> Phone:
    admin = world.admin.headers
    gates = (await client.get(f"{world.url}/gates", headers=admin)).json()
    gate = next((g for g in gates if g["name"] == gate_name), None)
    if gate is None:
        created = await client.post(f"{world.url}/gates", json={"name": gate_name}, headers=admin)
        assert created.status_code == 201, created.text
        gate = created.json()
    device = await client.post(
        f"{world.url}/gate-devices", json={"gate_id": gate["id"], "label": "Phone"}, headers=admin
    )
    assert device.status_code == 201, device.text
    enrolled = await client.post(
        "/api/gate/enrol", json={"enrol_code": device.json()["enrol_code"]}
    )
    assert enrolled.status_code == 200, enrolled.text
    return Phone(
        client,
        {"X-Gate-Token": enrolled.json()["token"]},
        enrolled.json()["device_id"],
        gate["id"],
    )


async def make_gate(client: AsyncClient, db: AsyncSession) -> tuple[World, Phone]:
    world = await make_world(db)
    await set_pin(db, world.guard_role_id)
    phone = await new_phone(client, world)
    started = await phone.start_shift(world.guard_role_id)
    assert started["status"] == 201, started
    return world, phone
