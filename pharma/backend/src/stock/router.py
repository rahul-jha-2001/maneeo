from typing import Any
from uuid import UUID

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.premises.dependencies import PremisesContext, get_premises_context
from src.shared.database import get_db_session
from src.shared.errors import Conflict, NotFound
from src.stock.medicines import medicine_key, today_ist
from src.stock.models import Medicine
from src.stock.schemas import (
    PRICE_FIELDS,
    MedicineCreate,
    MedicineListResponse,
    MedicineResponse,
    MedicineUpdate,
    to_medicine_response,
)

medicines_router = APIRouter(prefix="/api/premises/{premises_id}/medicines", tags=["medicines"])


def _clean_opt(val: str | None) -> str | None:
    if val is None:
        return None
    stripped = val.strip()
    return stripped or None


def _med_audit(med: Medicine) -> dict[str, Any]:
    return {
        "brand_name": med.brand_name,
        "generic_name": med.generic_name,
        "strength": med.strength,
        "dosage_form": med.dosage_form,
        "manufacturer": med.manufacturer,
        "pack_size": med.pack_size,
        "unit": med.unit,
        "barcode": med.barcode,
        "mrp_paise": med.mrp_paise,
        "sale_price_paise": med.sale_price_paise,
        "ptr_paise": med.ptr_paise,
        "ptc_paise": med.ptc_paise,
        "purchase_cost_paise": med.purchase_cost_paise,
        "is_active": med.is_active,
    }


@medicines_router.get("", response_model=MedicineListResponse)
async def list_medicines(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    q: str | None = Query(default=None),
    include_inactive: bool = Query(default=False),
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> MedicineListResponse:
    filters: list[Any] = [Medicine.premises_id == ctx.premises.id]
    if not include_inactive:
        filters.append(Medicine.is_active.is_(True))
    if q and q.strip():
        pattern = f"%{q.strip()}%"
        filters.append(
            or_(
                Medicine.brand_name.ilike(pattern),
                Medicine.generic_name.ilike(pattern),
            )
        )

    total = int((await db.execute(select(func.count(Medicine.id)).where(*filters))).scalar_one())
    rows = (
        (
            await db.execute(
                select(Medicine)
                .where(*filters)
                .order_by(func.lower(Medicine.brand_name).asc(), Medicine.id.asc())
                .limit(limit)
                .offset(offset)
            )
        )
        .scalars()
        .all()
    )
    return MedicineListResponse(
        items=[to_medicine_response(m) for m in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@medicines_router.post("", response_model=MedicineResponse, status_code=status.HTTP_201_CREATED)
async def create_medicine(
    body: MedicineCreate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> MedicineResponse:
    brand = body.brand_name.strip()
    strength = _clean_opt(body.strength)
    dosage_form = _clean_opt(body.dosage_form)
    pack_size = _clean_opt(body.pack_size)
    barcode = _clean_opt(body.barcode)
    key = medicine_key(brand, strength, dosage_form, pack_size)

    existing = (
        await db.execute(
            select(Medicine.id).where(
                Medicine.premises_id == ctx.premises.id,
                Medicine.name_key == key,
            )
        )
    ).scalar_one_or_none()
    if existing is not None:
        raise Conflict("medicine_exists", "A medicine with the same name and pack already exists")

    if barcode is not None:
        dup_bc = (
            await db.execute(
                select(Medicine.id).where(
                    Medicine.premises_id == ctx.premises.id,
                    Medicine.barcode == barcode,
                )
            )
        ).scalar_one_or_none()
        if dup_bc is not None:
            raise Conflict("barcode_exists", "A medicine with this barcode already exists")

    has_price = any(getattr(body, f) is not None for f in PRICE_FIELDS)
    med = Medicine(
        premises_id=ctx.premises.id,
        brand_name=brand,
        generic_name=_clean_opt(body.generic_name),
        strength=strength,
        dosage_form=dosage_form,
        manufacturer=_clean_opt(body.manufacturer),
        pack_size=pack_size,
        unit=_clean_opt(body.unit),
        barcode=barcode,
        name_key=key,
        on_hand=None,
        mrp_paise=body.mrp_paise,
        sale_price_paise=body.sale_price_paise,
        ptr_paise=body.ptr_paise,
        ptc_paise=body.ptc_paise,
        purchase_cost_paise=body.purchase_cost_paise,
        price_effective_from=today_ist() if has_price else None,
        price_source="manual" if has_price else None,
        is_active=True,
    )
    db.add(med)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        msg = str(exc.orig) if exc.orig else ""
        if "barcode" in msg:
            raise Conflict(
                "barcode_exists", "A medicine with this barcode already exists"
            ) from None
        raise Conflict("medicine_exists", "Medicine already exists") from None

    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="medicine.created",
        entity_type="medicine",
        entity_id=med.id,
        after=_med_audit(med),
    )
    await db.commit()
    await db.refresh(med)
    return to_medicine_response(med)


@medicines_router.get("/{medicine_id}", response_model=MedicineResponse)
async def get_medicine(
    medicine_id: UUID,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> MedicineResponse:
    med = (
        await db.execute(
            select(Medicine).where(
                Medicine.id == medicine_id,
                Medicine.premises_id == ctx.premises.id,
            )
        )
    ).scalar_one_or_none()
    if med is None:
        raise NotFound("medicine_not_found", "Medicine not found")
    return to_medicine_response(med)


@medicines_router.patch("/{medicine_id}", response_model=MedicineResponse)
async def update_medicine(
    medicine_id: UUID,
    body: MedicineUpdate,
    ctx: PremisesContext = Depends(get_premises_context),
    db: AsyncSession = Depends(get_db_session),
) -> MedicineResponse:
    med = (
        await db.execute(
            select(Medicine).where(
                Medicine.id == medicine_id,
                Medicine.premises_id == ctx.premises.id,
            )
        )
    ).scalar_one_or_none()
    if med is None:
        raise NotFound("medicine_not_found", "Medicine not found")

    before = _med_audit(med)
    updates = body.model_dump(exclude_unset=True)

    price_touched = any(f in updates and updates[f] is not None for f in PRICE_FIELDS)
    for field, value in updates.items():
        if field == "brand_name" and isinstance(value, str):
            value = value.strip()
        elif field in (
            "generic_name",
            "strength",
            "dosage_form",
            "manufacturer",
            "pack_size",
            "unit",
            "barcode",
        ):
            value = _clean_opt(value)
        setattr(med, field, value)

    new_key = medicine_key(med.brand_name, med.strength, med.dosage_form, med.pack_size)
    if new_key != med.name_key:
        dup = (
            await db.execute(
                select(Medicine.id).where(
                    Medicine.premises_id == ctx.premises.id,
                    Medicine.name_key == new_key,
                    Medicine.id != med.id,
                )
            )
        ).scalar_one_or_none()
        if dup is not None:
            raise Conflict(
                "medicine_exists", "A medicine with the same name and pack already exists"
            )
        med.name_key = new_key

    if "barcode" in updates and med.barcode is not None:
        dup_bc = (
            await db.execute(
                select(Medicine.id).where(
                    Medicine.premises_id == ctx.premises.id,
                    Medicine.barcode == med.barcode,
                    Medicine.id != med.id,
                )
            )
        ).scalar_one_or_none()
        if dup_bc is not None:
            raise Conflict("barcode_exists", "A medicine with this barcode already exists")

    if price_touched:
        med.price_effective_from = today_ist()
        med.price_source = "manual"

    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="medicine.updated",
        entity_type="medicine",
        entity_id=med.id,
        before=before,
        after=_med_audit(med),
    )
    await db.commit()
    await db.refresh(med)
    return to_medicine_response(med)
