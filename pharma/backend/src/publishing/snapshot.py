from collections.abc import Callable, Sequence
from datetime import datetime
from typing import Any
from uuid import UUID

from src.publishing.data import MedicineInfo, PremisesData
from src.publishing.rules.base import Rule
from src.publishing.rules.fields import PUBLISHABLE_FIELDS, Section
from src.stock.medicines import IST


def _filter_section(rule: Rule, section: Section, raw: dict[str, Any]) -> dict[str, Any]:
    allowed = rule.public.get(section, frozenset()) & PUBLISHABLE_FIELDS[section]
    return {k: v for k, v in raw.items() if k in allowed}


def build(
    rule: Rule,
    data: PremisesData,
    file_url: Callable[[UUID], str],
    now: datetime,
) -> dict[str, Any]:
    today = now.astimezone(IST).date()
    p = data.premises
    address_parts = [
        part.strip()
        for part in (p.address_line1, p.address_line2, p.city, p.pincode)
        if part and part.strip()
    ]
    address = ", ".join(address_parts) if address_parts else None

    premises_obj = _filter_section(
        rule,
        "premises",
        {
            "name": p.name,
            "address": address,
            "district": p.district,
            "pharmacy_type": p.pharmacy_type,
            "contact_phone": p.contact_phone,
        },
    )

    licences_list: list[dict[str, Any]] = []
    for lic in data.licences:
        if lic.status != "active":
            continue
        if lic.valid_until is not None and lic.valid_until < today:
            continue
        licences_list.append(
            _filter_section(
                rule,
                "licences",
                {
                    "licence_type": lic.licence_type,
                    "number": lic.number,
                    "holder_name": lic.holder_name,
                    "valid_until": lic.valid_until.isoformat() if lic.valid_until else None,
                },
            )
        )

    pharmacists_list: list[dict[str, Any]] = []
    for ph in data.pharmacists:
        if ph.status != "active":
            continue
        if ph.assigned_until is not None and ph.assigned_until < today:
            continue
        if ph.publish_consent_at is None:
            continue
        pharmacists_list.append(
            _filter_section(
                rule,
                "pharmacists",
                {
                    "name": ph.name,
                    "registration_number": ph.registration_number,
                    "council": ph.council,
                    "photo": file_url(ph.photo_file_id) if ph.photo_file_id else None,
                },
            )
        )

    stock_list = build_stock(rule, data.medicines)

    price_lists_out: list[dict[str, Any]] = []
    for pl in data.price_lists:
        if not pl.is_public:
            continue
        price_lists_out.append(
            _filter_section(
                rule,
                "price_lists",
                {
                    "manufacturer": pl.manufacturer,
                    "title": pl.title,
                    "version_label": pl.version_label,
                    "effective_from": pl.effective_from.isoformat() if pl.effective_from else None,
                    "file": file_url(pl.file_id),
                },
            )
        )

    return {
        "schema": 1,
        "rule_id": rule.id,
        "stock_display": rule.stock_display,
        "premises": premises_obj,
        "licences": licences_list,
        "pharmacists": pharmacists_list,
        "stock": stock_list,
        "price_lists": price_lists_out,
    }


def build_stock(rule: Rule, medicines: Sequence[MedicineInfo]) -> list[dict[str, Any]]:
    """The public stock list: active medicines with a known quantity, by name."""
    stock_meds = sorted(
        (m for m in medicines if m.is_active and m.on_hand is not None),
        key=lambda m: m.brand_name.casefold(),
    )
    stock_list: list[dict[str, Any]] = []
    for m in stock_meds:
        assert m.on_hand is not None
        stock_list.append(
            _filter_section(
                rule,
                "stock",
                {
                    "brand_name": m.brand_name,
                    "generic_name": m.generic_name,
                    "strength": m.strength,
                    "dosage_form": m.dosage_form,
                    "manufacturer": m.manufacturer,
                    "pack_size": m.pack_size,
                    "unit": m.unit,
                    "quantity": m.on_hand,
                    "availability": "available" if m.on_hand > 0 else "out_of_stock",
                    "mrp": m.mrp_paise,
                    "sale_price": m.sale_price_paise,
                    "ptr": m.ptr_paise,
                    "ptc": m.ptc_paise,
                },
            )
        )
    return stock_list
