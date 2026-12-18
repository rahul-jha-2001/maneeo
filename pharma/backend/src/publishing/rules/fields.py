from collections.abc import Mapping
from types import MappingProxyType
from typing import Literal

Section = Literal["premises", "licences", "pharmacists", "stock", "price_lists"]

PUBLISHABLE_FIELDS: Mapping[Section, frozenset[str]] = MappingProxyType(
    {
        "premises": frozenset({"name", "address", "district", "pharmacy_type", "contact_phone"}),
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
                "availability",
                "mrp",
                "sale_price",
                "ptr",
                "ptc",
            }
        ),
        "price_lists": frozenset(
            {"manufacturer", "title", "version_label", "effective_from", "file"}
        ),
    }
)

HOSPITAL_ONLY: frozenset[str] = frozenset({"ptr", "ptc"})
