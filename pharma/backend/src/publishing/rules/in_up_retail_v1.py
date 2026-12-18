from datetime import date
from types import MappingProxyType

from src.publishing.rules.base import Check, Rule

RULE = Rule(
    id="in-up-retail-v1",
    jurisdiction="IN-UP",
    pharmacy_type="retail",
    effective_from=date(2026, 11, 1),
    source_note=(
        "UP FSDA circular FSDA/OC/2026-27/3208 (06.10.2026), as reported; signed order not seen"
    ),
    public=MappingProxyType(
        {
            "premises": frozenset({"name", "address", "district", "contact_phone"}),
            "licences": frozenset({"licence_type", "number", "holder_name", "valid_until"}),
            "pharmacists": frozenset({"name", "registration_number", "council", "photo"}),
            "stock": frozenset(
                {
                    "brand_name",
                    "generic_name",
                    "strength",
                    "dosage_form",
                    "manufacturer",
                    "pack_size",
                    "unit",
                    "quantity",
                }
            ),
            "price_lists": frozenset(
                {"manufacturer", "title", "version_label", "effective_from", "file"}
            ),
        }
    ),
    checks=(
        Check(
            code="licence_present",
            blocking=True,
            licence_forms=frozenset({"form_20", "form_21"}),
        ),
        Check(code="licence_expiring", blocking=False),
        Check(code="pharmacist_present", blocking=True),
        Check(code="pharmacist_photo", blocking=True),
        Check(code="has_stock_items", blocking=True),
        Check(code="stock_fresh", blocking=False),
    ),
    stock_display="quantity",
    stale_after_days=7,
)
