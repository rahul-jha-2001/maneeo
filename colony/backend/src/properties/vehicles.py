import re
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.access import Access
from src.properties.common import audit, flush_unique
from src.properties.flats import find_flat
from src.properties.models import Vehicle
from src.properties.schemas import VehicleIn
from src.shared.errors import NotFound, Unprocessable


def _may_use(access: Access, flat_id: UUID) -> bool:
    return access.can("people") or flat_id in access.flat_ids


async def add_vehicle(db: AsyncSession, access: Access, body: VehicleIn) -> Vehicle:
    if not _may_use(access, body.flat_id):
        raise NotFound("flat_not_found", "Flat not found")
    await find_flat(db, access.society.id, body.flat_id)
    number = re.sub(r"[\s\-]", "", body.number).upper()
    if len(number) < 4 or not number.isalnum():
        raise Unprocessable("invalid_vehicle_number", "Check the vehicle number")
    vehicle = Vehicle(
        society_id=access.society.id, flat_id=body.flat_id, number=number, kind=body.kind
    )
    db.add(vehicle)
    await flush_unique(db, "vehicle_exists", "This vehicle is already added")
    audit(db, access, "vehicle.added", "vehicle", vehicle.id, fields=["kind", "number"])
    return vehicle


async def remove_vehicle(db: AsyncSession, access: Access, vehicle_id: UUID) -> None:
    vehicle = await db.scalar(
        select(Vehicle)
        .where(Vehicle.society_id == access.society.id, Vehicle.id == vehicle_id)
        .with_for_update()
    )
    if vehicle is None or not _may_use(access, vehicle.flat_id):
        raise NotFound("vehicle_not_found", "Vehicle not found")
    await db.delete(vehicle)
    audit(db, access, "vehicle.removed", "vehicle", vehicle.id, flat_id=str(vehicle.flat_id))
