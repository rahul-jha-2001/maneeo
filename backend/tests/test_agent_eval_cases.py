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


def test_prompt_examples_are_not_eval_cases() -> None:
    """An example copied from the eval would let the model score by memory."""
    from src.agent.prompts import ORDER_PARSE_SYSTEM

    examples = {
        line.removeprefix("Message: ").strip()
        for line in ORDER_PARSE_SYSTEM.splitlines()
        if line.startswith("Message: ")
    }
    assert examples, "prompt examples moved; update this test"
    assert examples.isdisjoint(message for _, message, _ in CASES)


# --- gold set -------------------------------------------------------------------------


def test_gold_cases_are_well_formed_and_unique() -> None:
    from tests.agent_eval.gold_cases import GOLD

    assert len(GOLD) >= 250
    messages = [m for _, m, _ in GOLD]
    assert len(messages) == len(set(messages))
    for category, message, items in GOLD:
        assert category and message.strip(), message
        for name, quantity, unit in items:
            assert name == name.lower() and name.strip(), (message, name)
            assert quantity is None or quantity > 0, (message, quantity)
            assert unit in _UNITS, (message, unit)


def test_gold_labels_only_use_amounts_written_in_the_message() -> None:
    """Catches labelling slips: a quantity or unit that the message never states."""
    from src.agent.grounding import _UNIT_WORDS, _quantities, tokens
    from tests.agent_eval.gold_cases import GOLD

    problems = []
    for _, message, items in GOLD:
        words = tokens(message)
        written = _quantities(words)
        units = {u for w in words if isinstance(u := _UNIT_WORDS.get(w), str)}
        for name, quantity, unit in items:
            if quantity is not None and not any(abs(float(w) - quantity) < 1e-9 for w in written):
                problems.append(f"{message!r}: {name} quantity {quantity} not written")
            if unit is not None and unit not in units:
                problems.append(f"{message!r}: {name} unit {unit} not written")
    assert problems == []


def test_prompt_examples_are_not_gold_cases() -> None:
    from src.agent.prompts import ORDER_PARSE_SYSTEM
    from tests.agent_eval.gold_cases import GOLD

    examples = {
        line.removeprefix("Message: ").strip()
        for line in ORDER_PARSE_SYSTEM.splitlines()
        if line.startswith("Message: ")
    }
    assert examples.isdisjoint(message for _, message, _ in GOLD)
