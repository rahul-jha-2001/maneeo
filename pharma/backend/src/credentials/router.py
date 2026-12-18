from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.credentials.models import Licence, Pharmacist
from src.credentials.schemas import (
    LicenceCreate,
    LicenceListResponse,
    LicenceResponse,
    LicenceUpdate,
    PharmacistCreate,
    PharmacistListResponse,
    PharmacistResponse,
    PharmacistUpdate,
)
from src.files.service import Purpose, get_private_file
from src.premises.dependencies import PremisesContext, get_premises_context
from src.shared.database import get_db_session
from src.shared.errors import NotFound, Unprocessable
from src.shared.models import utc_now

licences_router = APIRouter(prefix="/api/premises/{premises_id}/licences", tags=["licences"])
pharmacists_router = APIRouter(
    prefix="/api/premises/{premises_id}/pharmacists", tags=["pharmacists"]
)


async def _validate_file_purpose(
    db: AsyncSession,
    premises_id: UUID,
    file_id: UUID | None,
    expected: Purpose,
) -> None:
    if file_id is None:
        return
    stored = await get_private_file(db, premises_id, file_id)
    if stored.purpose != expected:
        raise Unprocessable(
            "wrong_file_purpose",
            f"Expected a file with purpose '{expected}', got '{stored.purpose}'",
        )


def _licence_audit(lic: Licence) -> dict[str, Any]:
    return {
        "licence_type": lic.licence_type,
        "number": lic.number,
        "holder_name": lic.holder_name,
        "issued_on": lic.issued_on.isoformat() if lic.issued_on else None,
        "valid_until": lic.valid_until.isoformat() if lic.valid_until else None,
        "status": lic.status,
        "document_file_id": str(lic.document_file_id) if lic.document_file_id else None,
    }


def _pharmacist_audit(p: Pharmacist) -> dict[str, Any]:
    return {
        "name": p.name,
        "registration_number": p.registration_number,
        "council": p.council,
        "photo_file_id": str(p.photo_file_id) if p.photo_file_id else None,
        "assigned_from": p.assigned_from.isoformat() if p.assigned_from else None,
        "assigned_until": p.assigned_until.isoformat() if p.assigned_until else None,
        "status": p.status,
        "publish_consent_at": p.publish_consent_at.isoformat() if p.publish_consent_at else None,
    }


@licences_router.get("", response_model=LicenceListResponse)
async def list_licences(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> LicenceListResponse:
    total = int(
        (
            await db.execute(
                select(func.count(Licence.id)).where(Licence.premises_id == ctx.premises.id)
            )
        ).scalar_one()
    )
    rows = (
        (
            await db.execute(
                select(Licence)
                .where(Licence.premises_id == ctx.premises.id)
                .order_by(Licence.created_at.asc())
                .limit(limit)
                .offset(offset)
            )
        )
        .scalars()
        .all()
    )
    return LicenceListResponse(
        items=[LicenceResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@licences_router.post("", response_model=LicenceResponse, status_code=status.HTTP_201_CREATED)
async def create_licence(
    body: LicenceCreate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Licence:
    await _validate_file_purpose(db, ctx.premises.id, body.document_file_id, "licence_document")
    lic = Licence(
        premises_id=ctx.premises.id,
        licence_type=body.licence_type,
        number=body.number.strip(),
        holder_name=body.holder_name.strip(),
        issued_on=body.issued_on,
        valid_until=body.valid_until,
        status=body.status,
        document_file_id=body.document_file_id,
    )
    db.add(lic)
    await db.flush()
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="licence.created",
        entity_type="licence",
        entity_id=lic.id,
        after=_licence_audit(lic),
    )
    await db.commit()
    await db.refresh(lic)
    return lic


@licences_router.get("/{licence_id}", response_model=LicenceResponse)
async def get_licence(
    licence_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Licence:
    lic = (
        await db.execute(
            select(Licence).where(Licence.id == licence_id, Licence.premises_id == ctx.premises.id)
        )
    ).scalar_one_or_none()
    if lic is None:
        raise NotFound("licence_not_found", "Licence not found")
    return lic


@licences_router.patch("/{licence_id}", response_model=LicenceResponse)
async def update_licence(
    licence_id: UUID,
    body: LicenceUpdate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Licence:
    lic = await get_licence(licence_id, ctx, db)
    before = _licence_audit(lic)
    updates = body.model_dump(exclude_unset=True)
    if "document_file_id" in updates:
        await _validate_file_purpose(
            db, ctx.premises.id, updates["document_file_id"], "licence_document"
        )
    for field, value in updates.items():
        if field in ("number", "holder_name") and isinstance(value, str):
            value = value.strip()
        setattr(lic, field, value)
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="licence.updated",
        entity_type="licence",
        entity_id=lic.id,
        before=before,
        after=_licence_audit(lic),
    )
    await db.commit()
    await db.refresh(lic)
    return lic


@licences_router.delete("/{licence_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_licence(
    licence_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    lic = await get_licence(licence_id, ctx, db)
    before = _licence_audit(lic)
    await db.delete(lic)
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="licence.deleted",
        entity_type="licence",
        entity_id=licence_id,
        before=before,
    )
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@pharmacists_router.get("", response_model=PharmacistListResponse)
async def list_pharmacists(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> PharmacistListResponse:
    total = int(
        (
            await db.execute(
                select(func.count(Pharmacist.id)).where(Pharmacist.premises_id == ctx.premises.id)
            )
        ).scalar_one()
    )
    rows = (
        (
            await db.execute(
                select(Pharmacist)
                .where(Pharmacist.premises_id == ctx.premises.id)
                .order_by(Pharmacist.created_at.asc())
                .limit(limit)
                .offset(offset)
            )
        )
        .scalars()
        .all()
    )
    return PharmacistListResponse(
        items=[PharmacistResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@pharmacists_router.post("", response_model=PharmacistResponse, status_code=status.HTTP_201_CREATED)
async def create_pharmacist(
    body: PharmacistCreate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Pharmacist:
    await _validate_file_purpose(db, ctx.premises.id, body.photo_file_id, "pharmacist_photo")
    pharm = Pharmacist(
        premises_id=ctx.premises.id,
        name=body.name.strip(),
        registration_number=body.registration_number.strip(),
        council=body.council.strip(),
        photo_file_id=body.photo_file_id,
        assigned_from=body.assigned_from,
        assigned_until=body.assigned_until,
        status=body.status,
        publish_consent_at=utc_now() if body.publish_consent else None,
    )
    db.add(pharm)
    await db.flush()
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="pharmacist.created",
        entity_type="pharmacist",
        entity_id=pharm.id,
        after=_pharmacist_audit(pharm),
    )
    await db.commit()
    await db.refresh(pharm)
    return pharm


@pharmacists_router.get("/{pharmacist_id}", response_model=PharmacistResponse)
async def get_pharmacist(
    pharmacist_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Pharmacist:
    pharm = (
        await db.execute(
            select(Pharmacist).where(
                Pharmacist.id == pharmacist_id,
                Pharmacist.premises_id == ctx.premises.id,
            )
        )
    ).scalar_one_or_none()
    if pharm is None:
        raise NotFound("pharmacist_not_found", "Pharmacist not found")
    return pharm


@pharmacists_router.patch("/{pharmacist_id}", response_model=PharmacistResponse)
async def update_pharmacist(
    pharmacist_id: UUID,
    body: PharmacistUpdate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Pharmacist:
    pharm = await get_pharmacist(pharmacist_id, ctx, db)
    before = _pharmacist_audit(pharm)
    updates = body.model_dump(exclude_unset=True)
    if "photo_file_id" in updates:
        await _validate_file_purpose(
            db, ctx.premises.id, updates["photo_file_id"], "pharmacist_photo"
        )
    if "publish_consent" in updates:
        consent = updates.pop("publish_consent")
        if consent is True:
            if pharm.publish_consent_at is None:
                pharm.publish_consent_at = utc_now()
        elif consent is False:
            pharm.publish_consent_at = None

    for field, value in updates.items():
        if field in ("name", "registration_number", "council") and isinstance(value, str):
            value = value.strip()
        setattr(pharm, field, value)

    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="pharmacist.updated",
        entity_type="pharmacist",
        entity_id=pharm.id,
        before=before,
        after=_pharmacist_audit(pharm),
    )
    await db.commit()
    await db.refresh(pharm)
    return pharm


@pharmacists_router.delete("/{pharmacist_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_pharmacist(
    pharmacist_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    pharm = await get_pharmacist(pharmacist_id, ctx, db)
    before = _pharmacist_audit(pharm)
    await db.delete(pharm)
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="pharmacist.deleted",
        entity_type="pharmacist",
        entity_id=pharmacist_id,
        before=before,
    )
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
