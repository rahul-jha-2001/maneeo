from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import CurrentUser, get_current_user
from src.properties.access import Access, get_access, require_admin, require_office
from src.properties.schemas import (
    BlockIn,
    BlockOut,
    FlatDetail,
    FlatIn,
    FlatOut,
    FlatPatch,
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
    raise NotImplementedError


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
    raise NotImplementedError


@router.get("/organizations/{organization_id}/members", response_model=list[OrgMemberOut])
async def list_organization_members(
    organization_id: UUID,
    user: CurrentUser = Depends(get_current_user),
    db: AsyncSession = Depends(get_db_session),
) -> list[OrgMemberOut]:
    """Builder owner."""
    raise NotImplementedError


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
    raise NotImplementedError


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
    raise NotImplementedError


@router.get(S, response_model=SocietyOut)
async def get_society(access: Access = Depends(get_access)) -> SocietyOut:
    raise NotImplementedError


@router.patch(S, response_model=SocietyOut)
async def update_society(
    body: SocietyPatch,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> SocietyOut:
    raise NotImplementedError


@router.get(S + "/blocks", response_model=list[BlockOut])
async def list_blocks(
    access: Access = Depends(get_access), db: AsyncSession = Depends(get_db_session)
) -> list[BlockOut]:
    raise NotImplementedError


@router.post(S + "/blocks", response_model=BlockOut, status_code=201)
async def create_block(
    body: BlockIn,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> BlockOut:
    raise NotImplementedError


@router.get(S + "/flats", response_model=list[FlatOut])
async def list_flats(
    block_id: UUID | None = None,
    q: str | None = Query(default=None, max_length=60),
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> list[FlatOut]:
    """``q`` matches the flat label or a resident's name."""
    raise NotImplementedError


@router.post(S + "/flats", response_model=FlatOut, status_code=201)
async def create_flat(
    body: FlatIn,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> FlatOut:
    raise NotImplementedError


@router.get(S + "/flats/{flat_id}", response_model=FlatDetail)
async def get_flat(
    flat_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> FlatDetail:
    """Office, or someone active in the flat."""
    raise NotImplementedError


@router.patch(S + "/flats/{flat_id}", response_model=FlatOut)
async def update_flat(
    flat_id: UUID,
    body: FlatPatch,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> FlatOut:
    raise NotImplementedError


@router.post(S + "/occupancies", response_model=OccupancyOut, status_code=201)
async def add_occupancy(
    body: OccupancyIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> OccupancyOut:
    raise NotImplementedError


@router.patch(S + "/occupancies/{occupancy_id}", response_model=OccupancyOut)
async def update_occupancy(
    occupancy_id: UUID,
    body: OccupancyPatch,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> OccupancyOut:
    raise NotImplementedError


@router.post(S + "/occupancies/{occupancy_id}/end", response_model=OccupancyOut)
async def end_occupancy(
    occupancy_id: UUID,
    body: OccupancyEnd,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> OccupancyOut:
    """Office, or an owner/tenant living in the flat ending a family member."""
    raise NotImplementedError


@router.post(S + "/vehicles", response_model=VehicleOut, status_code=201)
async def add_vehicle(
    body: VehicleIn,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> VehicleOut:
    """Office, or someone active in the flat."""
    raise NotImplementedError


@router.delete(S + "/vehicles/{vehicle_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_vehicle(
    vehicle_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    raise NotImplementedError


@router.get(S + "/memberships", response_model=list[MembershipOut])
async def list_memberships(
    access: Access = Depends(require_office), db: AsyncSession = Depends(get_db_session)
) -> list[MembershipOut]:
    """Invited and active people who work for or run the property."""
    raise NotImplementedError


@router.post(S + "/memberships", response_model=MembershipOut, status_code=201)
async def add_membership(
    body: MembershipIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> MembershipOut:
    raise NotImplementedError


@router.delete(S + "/memberships/{membership_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_membership(
    membership_id: UUID,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    raise NotImplementedError


@router.put(S + "/memberships/{membership_id}/pin", status_code=status.HTTP_204_NO_CONTENT)
async def set_guard_pin(
    membership_id: UUID,
    body: PinIn,
    access: Access = Depends(require_admin),
    db: AsyncSession = Depends(get_db_session),
) -> None:
    raise NotImplementedError


@router.get(S + "/imports/template")
async def import_template(access: Access = Depends(require_office)) -> Response:
    """An .xlsx with the expected headings and one example row."""
    raise NotImplementedError


@router.post(S + "/imports/preview", response_model=ImportPreview)
async def preview_import(
    file: UploadFile,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> ImportPreview:
    """Reads the sheet and reports every problem. Saves nothing."""
    raise NotImplementedError


@router.post(S + "/imports/confirm", response_model=ImportResult)
async def confirm_import(
    file: UploadFile,
    access: Access = Depends(require_office),
    db: AsyncSession = Depends(get_db_session),
) -> ImportResult:
    """The same file again. 422 import_has_problems if any row has a problem; all or nothing."""
    raise NotImplementedError
