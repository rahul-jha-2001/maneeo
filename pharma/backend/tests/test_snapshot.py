import uuid
from datetime import UTC, date, datetime, timedelta

from src.publishing.data import (
    LicenceInfo,
    MedicineInfo,
    PharmacistInfo,
    PremisesData,
    PremisesInfo,
    PriceListInfo,
)
from src.publishing.rules.in_up_hospital_v1 import RULE as HOSPITAL_V1
from src.publishing.rules.in_up_retail_v1 import RULE as RETAIL_V1
from src.publishing.snapshot import build

NOW = datetime(2026, 12, 18, 12, 0, tzinfo=UTC)


def _sample_data(*, pharmacy_type: str = "retail") -> PremisesData:
    photo_id = uuid.uuid4()
    pl_file_id = uuid.uuid4()
    return PremisesData(
        premises=PremisesInfo(
            id=uuid.uuid4(),
            name="Sharma Medical",
            slug="sharma-medical",
            address_line1="12 MG Road",
            address_line2="Hazratganj",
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
                holder_name="Ramesh Sharma",
                issued_on=date(2025, 1, 1),
                valid_until=date(2028, 1, 1),
                status="active",
            ),
            LicenceInfo(
                id=uuid.uuid4(),
                licence_type="form_21",
                number="RLF21UP002",
                holder_name="Ramesh Sharma",
                issued_on=date(2020, 1, 1),
                valid_until=date(2025, 1, 1),
                status="inactive",
            ),
        ),
        pharmacists=(
            PharmacistInfo(
                id=uuid.uuid4(),
                name="Active Consented",
                registration_number="UPPC-1",
                council="UP Pharmacy Council",
                photo_file_id=photo_id,
                assigned_from=date(2025, 1, 1),
                assigned_until=None,
                status="active",
                publish_consent_at=NOW,
            ),
            PharmacistInfo(
                id=uuid.uuid4(),
                name="No Consent",
                registration_number="UPPC-2",
                council="UP Pharmacy Council",
                photo_file_id=photo_id,
                assigned_from=date(2025, 1, 1),
                assigned_until=None,
                status="active",
                publish_consent_at=None,
            ),
            PharmacistInfo(
                id=uuid.uuid4(),
                name="Inactive Pharm",
                registration_number="UPPC-3",
                council="UP Pharmacy Council",
                photo_file_id=photo_id,
                assigned_from=date(2024, 1, 1),
                assigned_until=date(2026, 1, 1),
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
                on_hand=25,
                mrp_paise=3000,
                sale_price_paise=2800,
                ptr_paise=2100,
                ptc_paise=2800,
                purchase_cost_paise=1900,
                is_active=True,
            ),
            MedicineInfo(
                id=uuid.uuid4(),
                brand_name="Unknown Med",
                generic_name="Salt",
                strength=None,
                dosage_form=None,
                manufacturer=None,
                pack_size=None,
                unit=None,
                on_hand=None,
                mrp_paise=1000,
                sale_price_paise=1000,
                ptr_paise=800,
                ptc_paise=1000,
                purchase_cost_paise=700,
                is_active=True,
            ),
        ),
        price_lists=(
            PriceListInfo(
                id=uuid.uuid4(),
                manufacturer="Cipla",
                title="Cipla List",
                version_label="v1",
                effective_from=date(2026, 10, 1),
                file_id=pl_file_id,
                is_public=True,
            ),
        ),
        stock_verified_at=NOW - timedelta(days=1),
    )


def test_snapshot_keys_subset_of_rule_public() -> None:
    snap = build(RETAIL_V1, _sample_data(), lambda fid: f"/files/{fid}", NOW)
    assert set(snap["premises"].keys()) <= RETAIL_V1.public["premises"]
    for item in snap["licences"]:
        assert set(item.keys()) <= RETAIL_V1.public["licences"]
    for item in snap["pharmacists"]:
        assert set(item.keys()) <= RETAIL_V1.public["pharmacists"]
    for item in snap["stock"]:
        assert set(item.keys()) <= RETAIL_V1.public["stock"]
    for item in snap["price_lists"]:
        assert set(item.keys()) <= RETAIL_V1.public["price_lists"]


def test_retail_snapshot_has_no_ptr_ptc_or_cost() -> None:
    snap = build(RETAIL_V1, _sample_data(pharmacy_type="retail"), lambda fid: f"/files/{fid}", NOW)
    assert len(snap["stock"]) == 1
    item = snap["stock"][0]
    for forbidden in ("ptr", "ptc", "purchase_cost", "purchase_cost_paise", "mrp", "sale_price"):
        assert forbidden not in item


def test_hospital_snapshot_has_ptr_ptc() -> None:
    snap = build(
        HOSPITAL_V1, _sample_data(pharmacy_type="hospital"), lambda fid: f"/files/{fid}", NOW
    )
    assert len(snap["stock"]) == 1
    item = snap["stock"][0]
    assert item["ptr"] == 2100
    assert item["ptc"] == 2800
    assert "purchase_cost" not in item
    assert "purchase_cost_paise" not in item


def test_inactive_or_unconsented_pharmacist_excluded() -> None:
    snap = build(RETAIL_V1, _sample_data(), lambda fid: f"/files/{fid}", NOW)
    names = [p["name"] for p in snap["pharmacists"]]
    assert names == ["Active Consented"]


def test_unknown_stock_medicine_excluded() -> None:
    snap = build(RETAIL_V1, _sample_data(), lambda fid: f"/files/{fid}", NOW)
    brands = [m["brand_name"] for m in snap["stock"]]
    assert brands == ["Dolo 650"]


def test_quantity_display() -> None:
    snap = build(RETAIL_V1, _sample_data(), lambda fid: f"/files/{fid}", NOW)
    assert snap["stock_display"] == "quantity"
    assert snap["stock"][0]["quantity"] == 25
    assert "availability" not in snap["stock"][0]
