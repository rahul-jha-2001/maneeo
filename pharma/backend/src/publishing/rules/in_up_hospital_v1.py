from dataclasses import replace
from types import MappingProxyType

from src.publishing.rules.base import Check
from src.publishing.rules.in_up_retail_v1 import RULE as RETAIL_RULE

RULE = replace(
    RETAIL_RULE,
    id="in-up-hospital-v1",
    pharmacy_type="hospital",
    public=MappingProxyType(
        {
            **RETAIL_RULE.public,
            "stock": RETAIL_RULE.public["stock"] | frozenset({"ptr", "ptc"}),
        }
    ),
    checks=RETAIL_RULE.checks
    + (
        Check(
            code="medicine_prices",
            blocking=True,
            price_fields=frozenset({"ptr", "ptc"}),
        ),
    ),
)
