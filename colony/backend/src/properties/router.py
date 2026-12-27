from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, get_current_user
from src.properties import (
    flats,
    handover,
    importing,
    occupancies,
    organizations,
    societies,
    spreadsheet,
    staff,
    vehicles,
)
from src.properties.access import Access, get_access, require_admin, require_office
from src.properties.schemas import (
    BlockIn,
    BlockOut,
    FlatDetail,
    FlatIn,
    FlatOut,
    FlatPatch,
    HandoverIn,
    ImportPreview,
    ImportResult,
    MembershipIn,
    MembershipOut,
    OccupancyEnd,
    OccupancyIn,
    OccupancyOut,
    OccupancyPatch,
    OrgMemberIn,
    OrgMemberOut,
    PinIn,
    SocietyIn,
    SocietyOut,
    SocietyPatch,
    VehicleIn,
    VehicleOut,
)
from src.shared.database import get_db_session

router = APIRouter(prefix="/api", tags=["properties"])
S = "/societies/{society_id}"


@router.get("/organizations/{organization_id}/societies", response_model=list[SocietyOut])
async def list_societies(
    organization_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> list[SocietyOut]:
    """Builder owner or viewer."""
    await organizations.require_organization(db, organization_id, user.id, owner=False)
    rows = await organizations.list_societies(db, organization_id)
    return [SocietyOut.model_validate(row) for row in rows]


@router.post(
    "/organizations/{organization_id}/societies", response_model=SocietyOut, status_code=201
)
async def create_society(
    organization_id: UUID,
    body: SocietyIn,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> SocietyOut:
    """Builder owner."""
    await organizations.require_organization(db, organization_id, user.id)
    society = await organizations.create_society(db, organization_id, body, user.id)
    await db.commit()
    return SocietyOut.model_validate(society)


@router.get("/organizations/{organization_id}/members", response_model=list[OrgMemberOut])
async def list_organization_members(
    organization_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> list[OrgMemberOut]:
    """Builder owner."""
    await organizations.require_organization(db, organization_id, user.id)
    rows = await organizations.list_members(db, organization_id)
    return [OrgMemberOut.model_validate(row) for row in rows]


@router.post(
    "/organizations/{organization_id}/members", response_model=OrgMemberOut, status_code=201
)
async def add_organization_member(
    organization_id: UUID,
    body: OrgMemberIn,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> OrgMemberOut:
    """Builder owner."""
    await organizations.require_organization(db, organization_id, user.id)
    member = await organizations.add_member(db, organization_id, body, user.id)
    await db.commit()
    return OrgMemberOut.model_validate(member)


@router.delete(
    "/organizations/{organization_id}/members/{member_id}", status_code=status.HTTP_204_NO_CONTENT
)
async def remove_organization_member(
    organization_id: UUID,
    member_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """Builder owner. The last active owner cannot be removed (409 last_owner)."""
    await organizations.require_organization(db, organization_id, user.id)
    await organizations.remove_member(db, organization_id, member_id, user.id)
    await db.commit()


@router.get(S, response_model=SocietyOut)
async def get_society(access: Access = Depends(get_access)) -> SocietyOut:
    return SocietyOut.model_validate(access.society)


@router.patch(S, response_model=SocietyOut)
async def update_society(
    body: SocietyPatch,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> SocietyOut:
    society = societies.update_society(db, access, body)
    await db.commit()
    return SocietyOut.model_validate(society)


@router.post(S + "/handover", status_code=status.HTTP_204_NO_CONTENT)
async def hand_over_society(
    body: HandoverIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    """Builder owner. The residents' admin takes over and the builder's access ends."""
    await handover.hand_over(db, access, body)


@router.get(S + "/blocks", response_model=list[BlockOut])
async def list_blocks(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[BlockOut]:
    rows = await flats.list_blocks(db, access.society.id)
    return [BlockOut.model_validate(row) for row in rows]


@router.post(S + "/blocks", response_model=BlockOut, status_code=201)
async def create_block(
    body: BlockIn,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> BlockOut:
    block = await flats.create_block(db, access, body)
    await db.commit()
    return BlockOut.model_validate(block)


@router.get(S + "/flats", response_model=list[FlatOut])
async def list_flats(
    block_id: UUID | None = None,
    q: str | None = Query(default=None, max_length=60),
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> list[FlatOut]:
    """``q`` matches the flat label or a resident's name."""
    return await flats.list_flats(db, access.society.id, block_id, q)


@router.post(S + "/flats", response_model=FlatOut, status_code=201)
async def create_flat(
    body: FlatIn,
    access: Access = Depends(require_office),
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
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> FlatOut:
    flat = await flats.update_flat(db, access, flat_id, body)
    await db.commit()
    return flat


@router.post(S + "/occupancies", response_model=OccupancyOut, status_code=201)
async def add_occupancy(
    body: OccupancyIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> OccupancyOut:
    occupancy = await occupancies.add_occupancy(db, access, body)
    await db.commit()
    return OccupancyOut.model_validate(occupancy)


@router.patch(S + "/occupancies/{occupancy_id}", response_model=OccupancyOut)
async def update_occupancy(
    occupancy_id: UUID,
    body: OccupancyPatch,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> OccupancyOut:
    occupancy = await occupancies.update_occupancy(db, access, occupancy_id, body)
    await db.commit()
    return OccupancyOut.model_validate(occupancy)


@router.post(S + "/occupancies/{occupancy_id}/end", response_model=OccupancyOut)
async def end_occupancy(
    occupancy_id: UUID,
    body: OccupancyEnd,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> OccupancyOut:
    """Office, or an owner/tenant living in the flat ending a family member."""
    occupancy = await occupancies.end_occupancy(db, access, occupancy_id, body.ends_on)
    await db.commit()
    return OccupancyOut.model_validate(occupancy)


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


@router.get(S + "/memberships", response_model=list[MembershipOut])
async def list_memberships(
    access: Access = Depends(require_office), db: AsyncSession = Depends(get_db_session)
) -> list[MembershipOut]:
    """Invited and active people who work for or run the property."""
    rows = await staff.list_memberships(db, access.society.id)
    return [MembershipOut.model_validate(row) for row in rows]


@router.post(S + "/memberships", response_model=MembershipOut, status_code=201)
async def add_membership(
    body: MembershipIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> MembershipOut:
    membership = await staff.add_membership(db, access, body)
    await db.commit()
    return MembershipOut.model_validate(membership)


@router.delete(S + "/memberships/{membership_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_membership(
    membership_id: UUID,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await staff.remove_membership(db, access, membership_id)
    await db.commit()


@router.put(S + "/memberships/{membership_id}/pin", status_code=status.HTTP_204_NO_CONTENT)
async def set_guard_pin(
    membership_id: UUID,
    body: PinIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    await staff.set_guard_pin(db, access, membership_id, body.pin)
    await db.commit()


@router.get(S + "/imports/template")
async def import_template(access: Access = Depends(require_office)) -> Response:
    """An .xlsx with the expected headings and one example row."""
    return Response(
        spreadsheet.build_template(),
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": 'attachment; filename="flats.xlsx"'},
    )


@router.post(S + "/imports/preview", response_model=ImportPreview)
async def preview_import(
    file: UploadFile,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> ImportPreview:
    """Reads the sheet and reports every problem. Saves nothing."""
    return await importing.preview_import(db, access, file)


@router.post(S + "/imports/confirm", response_model=ImportResult)
async def confirm_import(
    file: UploadFile,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> ImportResult:
    """The same file again. 422 import_has_problems if any row has a problem; all or nothing."""
    result = await importing.confirm_import(db, access, file)
    await db.commit()
    return result
