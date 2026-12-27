from uuid import UUID

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.people import service
from src.people.schemas import PersonOut, PersonPatch
from src.properties.access import Access, get_access, require
from src.shared.database import get_db_session

router = APIRouter(prefix="/api/societies/{society_id}/people", tags=["people"])


@router.get("/{user_id}", response_model=PersonOut)
async def get_person(
    user_id: UUID,
    access: Access = Depends(get_access),
    db: AsyncSession = Depends(get_db_session),
) -> PersonOut:
    """Anyone in the society. How much is filled in depends on who asks."""
    return await service.page(db, access, user_id)


@router.patch("/{user_id}", response_model=PersonOut)
async def update_person(
    user_id: UUID,
    body: PersonPatch,
    access: Access = Depends(require("people")),
    db: AsyncSession = Depends(get_db_session),
) -> PersonOut:
    """Only until they log in for the first time (409 person_has_joined)."""
    return await service.update(db, access, user_id, body)
