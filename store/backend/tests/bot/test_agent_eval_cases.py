from collections import Counter

from tests.bot.agent_eval.cases import CASES

_UNITS = {None, "kg", "g", "l", "ml", "pc"}


def test_cases_are_well_formed() -> None:
    for category, message, items in CASES:
        assert category and message.strip(), (category, message)
        for name, quantity, unit, *_ in items:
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
    from src.bot.agent.prompts import ORDER_PARSE_SYSTEM

    examples = {
        line.removeprefix("Message: ").strip()
        for line in ORDER_PARSE_SYSTEM.splitlines()
        if line.startswith("Message: ")
    }
    assert examples, "prompt examples moved; update this test"
    assert examples.isdisjoint(message for _, message, _ in CASES)


# --- gold set -------------------------------------------------------------------------


def test_gold_cases_are_well_formed_and_unique() -> None:
    from tests.bot.agent_eval.gold_cases import GOLD

    assert len(GOLD) >= 250
    messages = [m for _, m, _ in GOLD]
    assert len(messages) == len(set(messages))
    for category, message, items in GOLD:
        assert category and message.strip(), message
        for name, quantity, unit, *_ in items:
            assert name == name.lower() and name.strip(), (message, name)
            assert quantity is None or quantity > 0, (message, quantity)
            assert unit in _UNITS, (message, unit)


def test_gold_labels_only_use_amounts_written_in_the_message() -> None:
    """Catches labelling slips: a quantity or unit that the message never states."""
    from src.bot.agent.grounding import _UNIT_WORDS, _quantities, tokens
    from tests.bot.agent_eval.gold_cases import GOLD

    problems = []
    for _, message, items in GOLD:
        words = tokens(message)
        written = _quantities(words)
        units = {u for w in words if isinstance(u := _UNIT_WORDS.get(w), str)}
        for name, quantity, unit, *_ in items:
            if quantity is not None and not any(abs(float(w) - quantity) < 1e-9 for w in written):
                problems.append(f"{message!r}: {name} quantity {quantity} not written")
            if unit is not None and unit not in units:
                problems.append(f"{message!r}: {name} unit {unit} not written")
    assert problems == []


def test_prompt_examples_are_not_gold_cases() -> None:
    from src.bot.agent.prompts import ORDER_PARSE_SYSTEM
    from tests.bot.agent_eval.gold_cases import GOLD

    examples = {
        line.removeprefix("Message: ").strip()
        for line in ORDER_PARSE_SYSTEM.splitlines()
        if line.startswith("Message: ")
    }
    assert examples.isdisjoint(message for _, message, _ in GOLD)


# --- cart-context set -------------------------------------------------------------------


def _amounts_written(message: str, items: list) -> list[str]:  # type: ignore[type-arg]
    from src.bot.agent.grounding import _UNIT_WORDS, _quantities, tokens

    words = tokens(message)
    written = _quantities(words)
    units = {u for w in words if isinstance(u := _UNIT_WORDS.get(w), str)}
    problems = []
    for name, quantity, unit, *_ in items:
        if quantity is not None and not any(abs(float(w) - quantity) < 1e-9 for w in written):
            problems.append(f"{message!r}: {name} quantity {quantity} not written")
        if unit is not None and unit not in units:
            problems.append(f"{message!r}: {name} unit {unit} not written")
    return problems


def test_cart_cases_cover_every_action_and_aur_both_ways() -> None:
    from tests.bot.agent_eval.cart_cases import CART_CASES

    actions = {it[3] for _, _, _, items in CART_CASES for it in items if len(it) == 5}
    assert {"add", "set", "increase", "decrease", "remove"} <= actions
    categories = [c for c, *_ in CART_CASES]
    assert categories.count("aur_and") >= 5 and categories.count("aur_more") >= 5
    assert len(CART_CASES) >= 80


def test_cart_cases_are_unique_and_well_formed() -> None:
    from tests.bot.agent_eval.cart_cases import CART_CASES

    messages = [(m, repr(cart)) for _, cart, m, _ in CART_CASES]
    assert len(messages) == len(set(messages))
    for _, cart, message, items in CART_CASES:
        assert sum(bool(line["last"]) for line in cart) <= 1, message
        for name, quantity, unit, *rest in items:
            assert name == name.lower() and name.strip(), (message, name)
            assert unit in _UNITS, (message, unit)
            if rest and rest[0] == "remove":
                assert (quantity, unit) == (None, None), message


def test_change_actions_name_an_existing_line() -> None:
    from tests.bot.agent_eval.cart_cases import CART_CASES

    for _, cart, msg, items in CART_CASES:
        lines = {line["line"] for line in cart}
        for it in items:
            if len(it) == 5 and it[3] != "add" and it[4] is not None:
                assert it[4] in lines, msg
            if len(it) == 5 and it[3] == "add":
                assert it[4] is None, msg


def test_cart_labels_only_use_amounts_written_in_the_message() -> None:
    from tests.bot.agent_eval.cart_cases import CART_CASES

    problems = [p for _, _, m, items in CART_CASES for p in _amounts_written(m, items)]
    assert problems == []


def test_negation_gold_cases_are_removes() -> None:
    from tests.bot.agent_eval.gold_cases import GOLD

    by_message = {m: items for _, m, items in GOLD}
    assert ("dal", None, None, "remove", None) in by_message["1 kg chawal, dal nahi chahiye"]
    negations = [items for c, _, items in GOLD if c == "negation"]
    assert all(any(len(it) == 5 and it[3] == "remove" for it in items) for items in negations)


def test_prompt_examples_are_not_cart_cases() -> None:
    from src.bot.agent.prompts import ORDER_PARSE_SYSTEM
    from tests.bot.agent_eval.cart_cases import CART_CASES

    examples = {
        line.removeprefix("Message: ").strip()
        for line in ORDER_PARSE_SYSTEM.splitlines()
        if line.startswith("Message: ")
    }
    assert examples.isdisjoint(m for _, _, m, _ in CART_CASES)


def test_scoring_compares_action_and_line() -> None:
    from scripts.bot.eval_agent_parse import _same

    want = [("maggi", None, None, "remove", 2), ("milk", 2, "l", "set", 3)]
    assert _same(
        [("maggi noodles", None, None, "remove", 2), ("amul milk", 2.0, "l", "set", 3)], want
    )
    assert not _same([("maggi", None, None, "remove", 1), ("milk", 2.0, "l", "set", 3)], want)
    assert not _same([("maggi", None, None, "add", None), ("milk", 2.0, "l", "set", 3)], want)
    assert _same([("rice", 2.0, "kg")], [("rice", 2, "kg")])  # 3-tuples mean add


def test_scoring_counts_cart_changes_only() -> None:
    """The gold sets label cart changes; a question ("tamatar kitne ka hai") is not one."""
    from decimal import Decimal

    from scripts.bot.eval_agent_parse import _as_items
    from src.bot.agent.parser import ParsedItem

    parsed = [ParsedItem("potato", Decimal(2), "kg"), ParsedItem("tomato", None, None, "ask")]
    assert _as_items(parsed) == [("potato", 2.0, "kg", "add", None)]
