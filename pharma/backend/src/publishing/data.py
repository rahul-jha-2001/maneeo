from dataclasses import dataclass
from datetime import date, datetime
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.credentials.models import Licence, Pharmacist
from src.premises.models import Premises
from src.pricing.models import PriceList
from src.shared.errors import NotFound
from src.stock.models import Medicine


@dataclass(frozen=True)
class PremisesInfo:
    id: UUID
    name: str
    slug: str
    address_line1: str | None
    address_line2: str | None
    city: str | None
    pincode: str | None
    district: str | None
    jurisdiction: str
    pharmacy_type: str
    contact_phone: str | None


@dataclass(frozen=True)
class LicenceInfo:
    id: UUID
    licence_type: str
    number: str
    holder_name: str
    issued_on: date | None
    valid_until: date | None
    status: str


@dataclass(frozen=True)
class PharmacistInfo:
    id: UUID
    name: str
    registration_number: str
    council: str
    photo_file_id: UUID | None
    assigned_from: date | None
    assigned_until: date | None
    status: str
    publish_consent_at: datetime | None


@dataclass(frozen=True)
class MedicineInfo:
    id: UUID
    brand_name: str
    generic_name: str | None
    strength: str | None
    dosage_form: str | None
    manufacturer: str | None
    pack_size: str | None
    unit: str | None
    on_hand: int | None
    mrp_paise: int | None
    sale_price_paise: int | None
    ptr_paise: int | None
    ptc_paise: int | None
    purchase_cost_paise: int | None
    is_active: bool


@dataclass(frozen=True)
class PriceListInfo:
    id: UUID
    manufacturer: str
    title: str
    version_label: str | None
    effective_from: date | None
    file_id: UUID
    is_public: bool


@dataclass(frozen=True)
class PremisesData:
    premises: PremisesInfo
    licences: tuple[LicenceInfo, ...]
    pharmacists: tuple[PharmacistInfo, ...]
    medicines: tuple[MedicineInfo, ...]
    price_lists: tuple[PriceListInfo, ...]
    stock_verified_at: datetime | None
    last_publish_error: str | None = None


async def load_premises_data(db: AsyncSession, premises_id: UUID) -> PremisesData:
    premises = (
        await db.execute(select(Premises).where(Premises.id == premises_id))
    ).scalar_one_or_none()
    if premises is None:
        raise NotFound("premises_not_found", "Premises not found")

    licences = (
        (
            await db.execute(
                select(Licence)
                .where(Licence.premises_id == premises_id)
                .order_by(Licence.created_at.asc())
            )
        )
        .scalars()
        .all()
    )
    pharmacists = (
        (
            await db.execute(
                select(Pharmacist)
                .where(Pharmacist.premises_id == premises_id)
                .order_by(Pharmacist.created_at.asc())
            )
        )
        .scalars()
        .all()
    )
    medicines = (
        (
            await db.execute(
                select(Medicine)
                .where(Medicine.premises_id == premises_id, Medicine.is_active.is_(True))
                .order_by(Medicine.brand_name.asc())
            )
        )
        .scalars()
        .all()
    )
    price_lists = (
        (
            await db.execute(
                select(PriceList)
                .where(PriceList.premises_id == premises_id)
                .order_by(PriceList.effective_from.desc().nullslast(), PriceList.created_at.desc())
            )
        )
        .scalars()
        .all()
    )

    return PremisesData(
        premises=PremisesInfo(
            id=premises.id,
            name=premises.name,
            slug=premises.slug,
            address_line1=premises.address_line1,
            address_line2=premises.address_line2,
            city=premises.city,
            pincode=premises.pincode,
            district=premises.district,
            jurisdiction=premises.jurisdiction,
            pharmacy_type=premises.pharmacy_type,
            contact_phone=premises.contact_phone,
        ),
        licences=tuple(
            LicenceInfo(
                id=lic.id,
                licence_type=lic.licence_type,
                number=lic.number,
                holder_name=lic.holder_name,
                issued_on=lic.issued_on,
                valid_until=lic.valid_until,
                status=lic.status,
            )
            for lic in licences
        ),
        pharmacists=tuple(
            PharmacistInfo(
                id=ph.id,
                name=ph.name,
                registration_number=ph.registration_number,
                council=ph.council,
                photo_file_id=ph.photo_file_id,
                assigned_from=ph.assigned_from,
                assigned_until=ph.assigned_until,
                status=ph.status,
                publish_consent_at=ph.publish_consent_at,
            )
            for ph in pharmacists
        ),
        medicines=tuple(
            MedicineInfo(
                id=m.id,
                brand_name=m.brand_name,
                generic_name=m.generic_name,
                strength=m.strength,
                dosage_form=m.dosage_form,
                manufacturer=m.manufacturer,
                pack_size=m.pack_size,
                unit=m.unit,
                on_hand=m.on_hand,
                mrp_paise=m.mrp_paise,
                sale_price_paise=m.sale_price_paise,
                ptr_paise=m.ptr_paise,
                ptc_paise=m.ptc_paise,
                purchase_cost_paise=m.purchase_cost_paise,
                is_active=m.is_active,
            )
            for m in medicines
        ),
        price_lists=tuple(
            PriceListInfo(
                id=pl.id,
                manufacturer=pl.manufacturer,
                title=pl.title,
                version_label=pl.version_label,
                effective_from=pl.effective_from,
                file_id=pl.file_id,
                is_public=pl.is_public,
            )
            for pl in price_lists
        ),
        stock_verified_at=premises.stock_verified_at,
        last_publish_error=premises.last_publish_error,
    )
