from collections import Counter

from tests.agent_eval.cases import CASES

_UNITS = {None, "kg", "g", "l", "ml", "pc"}


def test_cases_are_well_formed() -> None:
    for category, message, items in CASES:
        assert category and message.strip(), (category, message)
        for name, quantity, unit in items:
            assert name == name.lower() and name.strip(), (message, name)
            assert quantity is None or quantity > 0, (message, quantity)
            assert unit in _UNITS, (message, unit)


def test_messages_are_unique() -> None:
    counts = Counter(message for _, message, _ in CASES)
    assert [m for m, n in counts.items() if n > 1] == []


def test_every_category_has_cases() -> None:
    categories = Counter(category for category, _, _ in CASES)
    assert {"english", "hinglish", "devanagari", "typo", "no_item", "injection"} <= set(categories)
