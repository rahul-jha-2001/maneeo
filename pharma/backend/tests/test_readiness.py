import uuid
from dataclasses import replace
from datetime import UTC, date, datetime, timedelta

from src.publishing.data import (
    LicenceInfo,
    MedicineInfo,
    PharmacistInfo,
    PremisesData,
    PremisesInfo,
)
from src.publishing.readiness import evaluate
from src.publishing.rules.in_up_hospital_v1 import RULE as HOSPITAL_V1
from src.publishing.rules.in_up_retail_v1 import RULE as RETAIL_V1

TODAY = date(2026, 12, 18)
NOW = datetime(2026, 12, 18, 12, 0, tzinfo=UTC)


def _valid_data(*, pharmacy_type: str = "retail") -> PremisesData:
    return PremisesData(
        premises=PremisesInfo(
            id=uuid.uuid4(),
            name="Valid Pharmacy",
            slug="valid-pharmacy",
            address_line1="12 MG Road",
            address_line2=None,
            city="Lucknow",
            pincode="226001",
            district="Lucknow",
            jurisdiction="IN-UP",
            pharmacy_type=pharmacy_type,
            contact_phone="+919876543210",
        ),
        licences=(
            LicenceInfo(
                id=uuid.uuid4(),
                licence_type="form_20",
                number="RLF20UP001",
                holder_name="Owner",
                issued_on=date(2025, 1, 1),
                valid_until=date(2028, 1, 1),
                status="active",
            ),
        ),
        pharmacists=(
            PharmacistInfo(
                id=uuid.uuid4(),
                name="Dr Pharm",
                registration_number="UPPC-1",
                council="UP Pharmacy Council",
                photo_file_id=uuid.uuid4(),
                assigned_from=date(2025, 1, 1),
                assigned_until=None,
                status="active",
                publish_consent_at=NOW,
            ),
        ),
        medicines=(
            MedicineInfo(
                id=uuid.uuid4(),
                brand_name="Dolo 650",
                generic_name="Paracetamol",
                strength="650 mg",
                dosage_form="tablet",
                manufacturer="Micro Labs",
                pack_size="15 tabs",
                unit="strip",
                on_hand=20,
                mrp_paise=3000,
                sale_price_paise=2800,
                ptr_paise=2000,
                ptc_paise=2800,
                purchase_cost_paise=1800,
                is_active=True,
            ),
        ),
        price_lists=(),
        stock_verified_at=NOW,
    )


def test_missing_form20_or_21_blocks() -> None:
    data = replace(
        _valid_data(),
        licences=(
            LicenceInfo(
                id=uuid.uuid4(),
                licence_type="other",
                number="OTHER-1",
                holder_name="Owner",
                issued_on=None,
                valid_until=date(2028, 1, 1),
                status="active",
            ),
        ),
    )
    findings = evaluate(RETAIL_V1, data, TODAY)
    blocking = [f for f in findings if f.blocking]
    assert any(f.code == "licence_present" for f in blocking)


def test_expired_licence_blocks() -> None:
    data = replace(
        _valid_data(),
        licences=(
            LicenceInfo(
                id=uuid.uuid4(),
                licence_type="form_20",
                number="RLF20UP-OLD",
                holder_name="Owner",
                issued_on=date(2020, 1, 1),
                valid_until=TODAY - timedelta(days=1),
                status="active",
            ),
        ),
    )
    findings = evaluate(RETAIL_V1, data, TODAY)
    blocking = [f for f in findings if f.blocking]
    assert any(f.code == "licence_present" for f in blocking)


def test_pharmacist_without_photo_blocks() -> None:
    data = _valid_data()
    no_photo = replace(data.pharmacists[0], photo_file_id=None)
    data = replace(data, pharmacists=(no_photo,))
    findings = evaluate(RETAIL_V1, data, TODAY)
    blocking = [f for f in findings if f.blocking]
    assert any(f.code == "pharmacist_photo" for f in blocking)


def test_stale_stock_warns_not_blocks() -> None:
    data = replace(_valid_data(), stock_verified_at=NOW - timedelta(days=10))
    findings = evaluate(RETAIL_V1, data, TODAY)
    stale = [f for f in findings if f.code == "stock_fresh"]
    assert len(stale) == 1
    assert stale[0].blocking is False
    assert not any(f.blocking for f in findings)


def test_hospital_missing_ptc_blocks() -> None:
    data = _valid_data(pharmacy_type="hospital")
    no_ptc = replace(data.medicines[0], ptc_paise=None)
    data = replace(data, medicines=(no_ptc,))
    findings = evaluate(HOSPITAL_V1, data, TODAY)
    blocking = [f for f in findings if f.blocking]
    assert any(f.code == "medicine_prices" for f in blocking)
