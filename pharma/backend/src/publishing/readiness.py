from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any

from src.publishing.data import LicenceInfo, MedicineInfo, PharmacistInfo, PremisesData
from src.publishing.rules.base import Rule
from src.stock.medicines import IST


@dataclass(frozen=True)
class Finding:
    code: str
    blocking: bool
    message: str
    details: dict[str, Any]

    def to_dict(self) -> dict[str, Any]:
        return {
            "code": self.code,
            "blocking": self.blocking,
            "message": self.message,
            "details": self.details,
        }


def _is_valid_licence(lic: LicenceInfo, today: date) -> bool:
    if lic.status != "active":
        return False
    if lic.valid_until is not None and lic.valid_until < today:
        return False
    return True


def _is_publishable_pharmacist(ph: PharmacistInfo, today: date) -> bool:
    if ph.status != "active":
        return False
    if ph.assigned_until is not None and ph.assigned_until < today:
        return False
    return ph.publish_consent_at is not None


def _price_value(med: MedicineInfo, field: str) -> int | None:
    if field == "mrp":
        return med.mrp_paise
    if field == "sale_price":
        return med.sale_price_paise
    if field == "ptr":
        return med.ptr_paise
    if field == "ptc":
        return med.ptc_paise
    return None


def evaluate(rule: Rule, data: PremisesData, today: date) -> list[Finding]:
    findings: list[Finding] = []
    valid_licences = [lic for lic in data.licences if _is_valid_licence(lic, today)]
    publishable_pharmacists = [
        ph for ph in data.pharmacists if _is_publishable_pharmacist(ph, today)
    ]
    active_meds = [m for m in data.medicines if m.is_active]
    known_stock_meds = [m for m in active_meds if m.on_hand is not None]

    for check in rule.checks:
        if check.code == "licence_present":
            matching = [
                lic
                for lic in valid_licences
                if not check.licence_forms or lic.licence_type in check.licence_forms
            ]
            if not matching:
                findings.append(
                    Finding(
                        code="licence_present",
                        blocking=check.blocking,
                        message="At least one active, non-expired drug licence is required",
                        details={"required_forms": sorted(check.licence_forms)},
                    )
                )
        elif check.code == "licence_expiring":
            soon = today + timedelta(days=30)
            expiring = [
                lic
                for lic in valid_licences
                if lic.valid_until is not None and today <= lic.valid_until <= soon
            ]
            if expiring:
                findings.append(
                    Finding(
                        code="licence_expiring",
                        blocking=check.blocking,
                        message="One or more active licences expire within 30 days",
                        details={
                            "count": len(expiring),
                            "licence_ids": [str(lic.id) for lic in expiring],
                        },
                    )
                )
        elif check.code == "pharmacist_present":
            if not publishable_pharmacists:
                findings.append(
                    Finding(
                        code="pharmacist_present",
                        blocking=check.blocking,
                        message="At least one active pharmacist with publish consent is required",
                        details={},
                    )
                )
        elif check.code == "pharmacist_photo":
            missing_photo = [ph for ph in publishable_pharmacists if ph.photo_file_id is None]
            if missing_photo:
                findings.append(
                    Finding(
                        code="pharmacist_photo",
                        blocking=check.blocking,
                        message="Every publishable pharmacist must have a photo uploaded",
                        details={
                            "count": len(missing_photo),
                            "pharmacist_ids": [str(ph.id) for ph in missing_photo],
                        },
                    )
                )
        elif check.code == "has_stock_items":
            if not known_stock_meds:
                findings.append(
                    Finding(
                        code="has_stock_items",
                        blocking=check.blocking,
                        message="At least one active medicine with known stock is required",
                        details={},
                    )
                )
        elif check.code == "stock_fresh":
            is_stale = True
            if data.stock_verified_at is not None:
                verified_date = data.stock_verified_at.astimezone(IST).date()
                is_stale = (today - verified_date).days > rule.stale_after_days
            if is_stale:
                findings.append(
                    Finding(
                        code="stock_fresh",
                        blocking=check.blocking,
                        message=(
                            f"Stock has not been verified within the last "
                            f"{rule.stale_after_days} days"
                        ),
                        details={"stale_after_days": rule.stale_after_days},
                    )
                )
        elif check.code == "medicine_prices":
            missing_meds = [
                m
                for m in known_stock_meds
                if any(_price_value(m, pf) is None for pf in check.price_fields)
            ]
            if missing_meds:
                findings.append(
                    Finding(
                        code="medicine_prices",
                        blocking=check.blocking,
                        message="Required price fields are missing on some medicines",
                        details={
                            "required_fields": sorted(check.price_fields),
                            "count": len(missing_meds),
                        },
                    )
                )

    unknown_count = sum(1 for m in active_meds if m.on_hand is None)
    if unknown_count > 0:
        findings.append(
            Finding(
                code="unknown_stock_items",
                blocking=False,
                message=(
                    f"{unknown_count} active medicine(s) have unknown stock and will be omitted"
                ),
                details={"count": unknown_count},
            )
        )

    above_mrp_count = sum(
        1
        for m in active_meds
        if m.sale_price_paise is not None
        and m.mrp_paise is not None
        and m.sale_price_paise > m.mrp_paise
    )
    if above_mrp_count > 0:
        findings.append(
            Finding(
                code="sale_price_above_mrp",
                blocking=False,
                message=f"{above_mrp_count} medicine(s) have sale price higher than MRP",
                details={"count": above_mrp_count},
            )
        )

    return findings
