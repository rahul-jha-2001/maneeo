from dataclasses import replace
from datetime import date

import pytest

from src.publishing.rules import registry
from src.publishing.rules.fields import HOSPITAL_ONLY, PUBLISHABLE_FIELDS
from src.publishing.rules.in_up_retail_v1 import RULE as RETAIL_V1


def test_rule_ids_unique() -> None:
    ids = [r.id for r in registry.RULES]
    assert len(ids) == len(set(ids))


def test_rules_only_use_publishable_fields() -> None:
    for rule in registry.RULES:
        for section, fields in rule.public.items():
            assert section in PUBLISHABLE_FIELDS
            assert fields <= PUBLISHABLE_FIELDS[section], (
                f"Rule {rule.id} section {section} contains unpublishable fields: "
                f"{fields - PUBLISHABLE_FIELDS[section]}"
            )


def test_retail_rules_never_publish_hospital_only_fields() -> None:
    for rule in registry.RULES:
        if rule.pharmacy_type == "retail":
            stock_fields = rule.public.get("stock", frozenset())
            assert stock_fields.isdisjoint(HOSPITAL_ONLY)


def test_no_rule_publishes_purchase_cost() -> None:
    for fields in PUBLISHABLE_FIELDS.values():
        assert "purchase_cost" not in fields
        assert "purchase_cost_paise" not in fields
    for rule in registry.RULES:
        for fields in rule.public.values():
            assert "purchase_cost" not in fields
            assert "purchase_cost_paise" not in fields


def test_rule_for_picks_latest_effective(monkeypatch: pytest.MonkeyPatch) -> None:
    v2 = replace(RETAIL_V1, id="in-up-retail-v2", effective_from=date(2027, 6, 1))
    monkeypatch.setattr(registry, "RULES", registry.RULES + (v2,))

    assert registry.rule_for("IN-UP", "retail", date(2026, 12, 18)).id == "in-up-retail-v1"
    assert registry.rule_for("IN-UP", "retail", date(2027, 6, 1)).id == "in-up-retail-v2"
    assert registry.rule_for("IN-UP", "retail", date(2028, 1, 1)).id == "in-up-retail-v2"


def test_rule_for_before_effective_raises() -> None:
    with pytest.raises(registry.NoRuleError):
        registry.rule_for("IN-UP", "retail", date(2026, 10, 31))


def test_up_rules_show_quantity() -> None:
    for ptype in ("retail", "hospital"):
        rule = registry.rule_for("IN-UP", ptype, date(2026, 12, 18))
        assert rule.stock_display == "quantity"
        assert rule.stale_after_days == 7
