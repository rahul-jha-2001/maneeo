from datetime import date

from src.publishing.rules.base import Rule
from src.publishing.rules.in_up_hospital_v1 import RULE as IN_UP_HOSPITAL_V1
from src.publishing.rules.in_up_retail_v1 import RULE as IN_UP_RETAIL_V1


class NoRuleError(Exception):
    pass


RULES: tuple[Rule, ...] = (
    IN_UP_RETAIL_V1,
    IN_UP_HOSPITAL_V1,
)


def rule_for(jurisdiction: str, pharmacy_type: str, on: date) -> Rule:
    candidates = [
        r
        for r in RULES
        if r.jurisdiction == jurisdiction
        and r.pharmacy_type == pharmacy_type
        and r.effective_from <= on
    ]
    if not candidates:
        raise NoRuleError(
            f"No disclosure rule for jurisdiction={jurisdiction!r}, "
            f"pharmacy_type={pharmacy_type!r} on {on.isoformat()}"
        )
    return max(candidates, key=lambda r: r.effective_from)


def rule_by_id(rule_id: str) -> Rule:
    for r in RULES:
        if r.id == rule_id:
            return r
    raise NoRuleError(f"Unknown disclosure rule id: {rule_id!r}")
