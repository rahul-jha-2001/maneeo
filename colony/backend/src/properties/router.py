from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties import (
    flat_users,
    flats,
    importing,
    parking,
    societies,
    spreadsheet,
    staff,
    vehicles,
)
from src.properties.access import Access, get_access, require
from src.properties.schemas import (
    BlockIn,
    BlockOut,
    FlatDetail,
    FlatIn,
    FlatOut,
    FlatPatch,
    FlatUserEnd,
    FlatUserIn,
    FlatUserOut,
    FlatUserPatch,
    ImportPreview,
    ImportResult,
    ParkingSlotIn,
    ParkingSlotOut,
    ParkingSlotPatch,
    PinIn,
    SocietyOut,
    SocietyPatch,
    SocietyRoleIn,
    SocietyRoleOut,
    VehicleIn,
    VehicleOut,
)
from src.shared.database import get_db_session

router = APIRouter(prefix="/api", tags=["properties"])
S = "/societies/{society_id}"


@router.get(S, response_model=SocietyOut)
async def get_society(access: Access = Depends(get_access)) -> SocietyOut:
    return SocietyOut.model_validate(access.society)


@router.patch(S, response_model=SocietyOut)
async def update_society(
    body: SocietyPatch,
    access: Access = Depends(require("settings")),
    db: AsyncSession = Depends(get_db_session),
) -> SocietyOut:
    society = societies.update_society(db, access, body)
    await db.commit()
    return SocietyOut.model_validate(society)


@router.get(S + "/blocks", response_model=list[BlockOut])
async def list_blocks(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[BlockOut]:
    rows = await flats.list_blocks(db, access.society.id)
    return [BlockOut.model_validate(row) for row in rows]


@router.post(S + "/blocks", response_model=BlockOut, status_code=201)
async def create_block(
    body: BlockIn,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> BlockOut:
    block = await flats.create_block(db, access, body)
    await db.commit()
    return BlockOut.model_validate(block)


@router.get(S + "/flats", response_model=list[FlatOut])
async def list_flats(
    block_id: UUID | None = None,
    q: str | None = Query(default=None, max_length=60),
    access: Access = Depends(require("see_people", or_in_a_block=True)),
    db: AsyncSession = Depends(get_db_session),
) -> list[FlatOut]:
    """``q`` matches the flat label or a resident's name."""
    return await flats.list_flats(db, access, block_id, q)


@router.post(S + "/flats", response_model=FlatOut, status_code=201)
async def create_flat(
    body: FlatIn,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> FlatOut:
    flat = await flats.create_flat(db, access, body)
    await db.commit()
    return flat


@router.get(S + "/flats/{flat_id}", response_model=FlatDetail)
async def get_flat(
    flat_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> FlatDetail:
    """Office, or someone active in the flat."""
    return await flats.flat_detail(db, access, flat_id)


@router.patch(S + "/flats/{flat_id}", response_model=FlatOut)
async def update_flat(
    flat_id: UUID,
    body: FlatPatch,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> FlatOut:
    flat = await flats.update_flat(db, access, flat_id, body)
    await db.commit()
    return flat


@router.post(S + "/flat-users", response_model=FlatUserOut, status_code=201)
async def add_flat_user(
    body: FlatUserIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> FlatUserOut:
    flat_user = await flat_users.add_flat_user(db, access, body)
    await db.commit()
    return flat_user


@router.patch(S + "/flat-users/{flat_user_id}", response_model=FlatUserOut)
async def update_flat_user(
    flat_user_id: UUID,
    body: FlatUserPatch,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> FlatUserOut:
    flat_user = await flat_users.update_flat_user(db, access, flat_user_id, body)
    await db.commit()
    return flat_user


@router.post(S + "/flat-users/{flat_user_id}/end", response_model=FlatUserOut)
async def end_flat_user(
    flat_user_id: UUID,
    body: FlatUserEnd,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> FlatUserOut:
    """Office, or an owner/tenant living in the flat ending a family member."""
    flat_user = await flat_users.end_flat_user(db, access, flat_user_id, body.ends_on)
    await db.commit()
    return flat_user


@router.post(S + "/vehicles", response_model=VehicleOut, status_code=201)
async def add_vehicle(
    body: VehicleIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VehicleOut:
    """Office, or someone active in the flat."""
    vehicle = await vehicles.add_vehicle(db, access, body)
    await db.commit()
    return VehicleOut.model_validate(vehicle)


@router.delete(S + "/vehicles/{vehicle_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_vehicle(
    vehicle_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await vehicles.remove_vehicle(db, access, vehicle_id)
    await db.commit()


@router.get(S + "/parking-slots", response_model=list[ParkingSlotOut])
async def list_parking_slots(
    access: Access = Depends(require("see_people")), db: AsyncSession = Depends(get_db_session)
) -> list[ParkingSlotOut]:
    return await parking.list_slots(db, access.society.id)


@router.post(S + "/parking-slots", response_model=ParkingSlotOut, status_code=201)
async def add_parking_slot(
    body: ParkingSlotIn,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> ParkingSlotOut:
    slot = await parking.add_slot(db, access, body)
    await db.commit()
    return slot


@router.patch(S + "/parking-slots/{slot_id}", response_model=ParkingSlotOut)
async def update_parking_slot(
    slot_id: UUID,
    body: ParkingSlotPatch,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> ParkingSlotOut:
    slot = await parking.update_slot(db, access, slot_id, body)
    await db.commit()
    return slot


@router.get(S + "/society-roles", response_model=list[SocietyRoleOut])
async def list_society_roles(
    access: Access = Depends(require("staff")), db: AsyncSession = Depends(get_db_session)
) -> list[SocietyRoleOut]:
    """Everyone who works for or runs the society."""
    return await staff.list_society_roles(db, access.society.id)


@router.post(S + "/society-roles", response_model=SocietyRoleOut, status_code=201)
async def add_society_role(
    body: SocietyRoleIn,
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> SocietyRoleOut:
    society_role = await staff.add_society_role(db, access, body)
    await db.commit()
    return society_role


@router.delete(S + "/society-roles/{role_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_society_role(
    role_id: UUID,
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await staff.remove_society_role(db, access, role_id)
    await db.commit()


@router.put(S + "/society-roles/{role_id}/pin", status_code=status.HTTP_204_NO_CONTENT)
async def set_guard_pin(
    role_id: UUID,
    body: PinIn,
    access: Access = Depends(require("staff")),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await staff.set_guard_pin(db, access, role_id, body.pin)
    await db.commit()


@router.get(S + "/imports/template")
async def import_template(access: Access = Depends(require("people"))) -> Response:
    """An .xlsx with the expected headings and one example row."""
    return Response(
        spreadsheet.build_template(),
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": 'attachment; filename="flats.xlsx"'},
    )


@router.post(S + "/imports/preview", response_model=ImportPreview)
async def preview_import(
    file: UploadFile,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> ImportPreview:
    """Reads the sheet and reports every problem. Saves nothing."""
    return await importing.preview_import(db, access, file)


@router.post(S + "/imports/confirm", response_model=ImportResult)
async def confirm_import(
    file: UploadFile,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> ImportResult:
    """The same file again. 422 import_has_problems if any row has a problem; all or nothing."""
    result = await importing.confirm_import(db, access, file)
    await db.commit()
    return result
