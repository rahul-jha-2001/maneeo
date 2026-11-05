from decimal import Decimal

import pytest

from maneeo_bot.agent.grounding import ground


def g(said: str, quantity: float | None, unit: str | None, message: str | None = None):  # type: ignore[no-untyped-def]
    return ground(message if message is not None else said, said, quantity, unit)


def test_said_must_appear_in_the_message() -> None:
    assert ground("2 kg rice", "2 kg rice", 2, "kg") is not None
    assert ground("same as last time", "rice", None, None) is None


def test_said_matching_ignores_case_spacing_and_punctuation() -> None:
    assert ground("Bhaiya, 3 PACKET  maggi!!", "3 packet maggi", 3, "pc") is not None


def test_empty_said_is_rejected() -> None:
    assert ground("2 kg rice", "  ", 2, "kg") is None


def test_quantity_without_a_written_number_becomes_null() -> None:
    assert g("@kg chawal", 1, "kg") == (None, "kg")
    assert g("kilo wala atta", 1, "kg") == (None, "kg")


@pytest.mark.parametrize(
    ("said", "quantity", "unit", "expected"),
    [
        ("2 kg rice", 2, "kg", (Decimal(2), "kg")),
        ("1.5 kg onions", 1.5, "kg", (Decimal("1.5"), "kg")),
        ("500g sugar", 500, "g", (Decimal(500), "g")),
        ("aadha kilo chawal", 0.5, "kg", (Decimal("0.5"), "kg")),
        ("dedh kilo cheeni", 1.5, "kg", (Decimal("1.5"), "kg")),
        ("ek packet namak", 1, "pc", (Decimal(1), "pc")),
        ("२ किलो चावल", 2, "kg", (Decimal(2), "kg")),
        ("आधा किलो चीनी", 0.5, "kg", (Decimal("0.5"), "kg")),
        ("2 dozen eggs", 24, "pc", (Decimal(24), "pc")),
    ],
)
def test_written_quantities_are_kept(
    said: str, quantity: float, unit: str, expected: tuple[Decimal, str]
) -> None:
    assert g(said, quantity, unit) == expected


def test_a_converted_number_is_replaced_by_the_one_written() -> None:
    assert g("500 g sugar", 0.5, "g") == (Decimal(500), "g")


def test_a_mismatched_number_with_several_candidates_becomes_null() -> None:
    assert g("2 packet 500g maggi", 7, "pc") == (None, "pc")


def test_unit_not_written_becomes_null() -> None:
    assert g("2 parle-g", 2, "pc") == (Decimal(2), None)


def test_wrong_unit_is_replaced_by_the_one_written() -> None:
    assert g("1 litre milk", 1, "kg") == (Decimal(1), "l")


@pytest.mark.parametrize(
    ("said", "unit"),
    [
        ("1kg rice", "kg"),
        ("2 kilo aloo", "kg"),
        ("250 gram tea", "g"),
        ("1 ltr oil", "l"),
        ("200ml juice", "ml"),
        ("3 pkt maggi", "pc"),
        ("एक लीटर दूध", "l"),
        ("दो पैकेट नमक", "pc"),
    ],
)
def test_unit_words_are_recognised(said: str, unit: str) -> None:
    result = g(said, None, unit)
    assert result is not None and result[1] == unit


def test_hyphenated_brand_is_one_word() -> None:
    assert g("2 parle-g", 2, None) == (Decimal(2), None)
    assert g("3 7-up", 3, None) == (Decimal(3), None)


@pytest.mark.parametrize(
    ("said", "quantity", "expected"),
    [
        ("sava kilo cheeni", 1.25, Decimal("1.25")),
        ("sawa kilo cheeni", 1.25, Decimal("1.25")),
        ("paune kilo dal", 0.75, Decimal("0.75")),
        ("paune 2 kg aloo", 1.75, Decimal("1.75")),
        ("sade teen kilo atta", 3.5, Decimal("3.5")),
        ("saadhe 2 litre doodh", 2.5, Decimal("2.5")),
        ("sava do kilo chawal", 2.25, Decimal("2.25")),
        ("सवा किलो चीनी", 1.25, Decimal("1.25")),
        ("पौने दो किलो आलू", 1.75, Decimal("1.75")),
        ("साढ़े तीन किलो आटा", 3.5, Decimal("3.5")),
    ],
)
def test_sava_saadhe_paune_are_understood(said: str, quantity: float, expected: Decimal) -> None:
    result = g(said, quantity, "kg")
    assert result is not None and result[0] == expected


def test_paune_two_is_never_read_as_two() -> None:
    result = g("paune 2 kg aloo", 2, "kg")
    assert result is not None and result[0] is None  # disagreement: ask, don't guess


def test_disagreeing_number_becomes_null_rather_than_replaced() -> None:
    assert g("3 kg rice", 5, "kg") == (None, "kg")


def test_unit_conversion_slip_is_still_corrected() -> None:
    assert g("500 g sugar", 0.5, "g") == (Decimal(500), "g")
    assert g("250 ml oil", 0.25, "ml") == (Decimal(250), "ml")


@pytest.mark.parametrize(
    ("said", "quantity", "unit", "expected"),
    [
        # a pao is a quarter kilo; a number before it counts quarters
        ("ek pao besan", 0.25, "kg", (Decimal("0.25"), "kg")),
        ("pao besan", 0.25, "kg", (Decimal("0.25"), "kg")),
        ("do pao chawal", 0.5, "kg", (Decimal("0.5"), "kg")),
        ("teen pav cheeni", 0.75, "kg", (Decimal("0.75"), "kg")),
        ("ek पाव बेसन", 0.25, "kg", (Decimal("0.25"), "kg")),
        # the model left the unit out: pao alone still means kilo
        ("ek pao besan", 0.25, None, (Decimal("0.25"), "kg")),
        # pao with its own unit word keeps that unit
        ("pav kilo cheeni", 0.25, "kg", (Decimal("0.25"), "kg")),
        ("ek pav litre tel", 0.25, "l", (Decimal("0.25"), "l")),
    ],
)
def test_pao_is_a_quarter_kilo(
    said: str, quantity: float, unit: str | None, expected: tuple[Decimal, str]
) -> None:
    assert g(said, quantity, unit) == expected


def test_one_pao_is_never_read_as_one() -> None:
    assert g("ek pao besan", 1, "kg") == (None, "kg")  # disagreement: ask, don't guess


@pytest.mark.parametrize(
    ("said", "quantity", "unit", "expected"),
    [
        # money: what the customer wants to spend
        ("10 rupaye ka dhaniya", 10, "rs", (Decimal(10), "rs")),
        ("50 rs ka tel", 50, "rs", (Decimal(50), "rs")),
        ("₹30 ki bhindi", 30, "rs", (Decimal(30), "rs")),
        ("20 ki mirchi", 20, "rs", (Decimal(20), "rs")),  # "<number> ka/ki/ke" is money
        ("20 ki mirchi", 20, None, (Decimal(20), "rs")),
        ("20 रुपये की मिर्ची", 20, "rs", (Decimal(20), "rs")),
        ("2 kilo ka atta", 2, "kg", (Decimal(2), "kg")),  # a unit word wins over "ka"
        # pack words are pieces
        ("2 pudiya haldi", 2, "pc", (Decimal(2), "pc")),
        ("ek thaili doodh", 1, "pc", (Decimal(1), "pc")),
        ("3 botal pani", 3, "pc", (Decimal(3), "pc")),
        ("ek dabba ghee", 1, "pc", (Decimal(1), "pc")),
        ("do nag sabun", 2, "pc", (Decimal(2), "pc")),
        ("do gaddi dhaniya", 2, "pc", (Decimal(2), "pc")),
        ("ek guchha kela", 1, "pc", (Decimal(1), "pc")),
        # a joda is a pair
        ("ek joda cell", 2, "pc", (Decimal(2), "pc")),
        ("do jodi cell", 4, "pc", (Decimal(4), "pc")),
        # spelling
        ("pauna kilo dal", 0.75, "kg", (Decimal("0.75"), "kg")),
    ],
)
def test_money_pack_words_and_pairs(
    said: str, quantity: float, unit: str | None, expected: tuple[Decimal, str]
) -> None:
    assert g(said, quantity, unit) == expected


@pytest.mark.parametrize(
    ("word", "expected"),
    [("2", True), ("kg", True), ("aadha", True), ("pao", True), ("dozen", True),
     ("ki", True), ("sava", True), ("rupaye", True), ("salt", False), ("maggi", False)],
)  # fmt: skip
def test_amount_words(word: str, expected: bool) -> None:
    from maneeo_bot.agent.grounding import is_amount_word

    assert is_amount_word(word) is expected


@pytest.mark.parametrize(
    ("said", "quantity", "unit", "name", "expected"),
    [
        # the G of Parle-G is part of the name, not grams
        ("2 parle G", 2, "g", "parle-g", (Decimal(2), None)),
        ("2 parle g", 2, None, "parle g", (Decimal(2), None)),
        # a real unit next to such a name still counts
        ("500 g parle-g", 500, "g", "parle-g", (Decimal(500), "g")),
        ("2 kg chawal", 2, "kg", "rice", (Decimal(2), "kg")),
    ],
)
def test_a_letter_of_the_name_is_not_a_unit(
    said: str, quantity: float, unit: str | None, name: str, expected: tuple[Decimal, str | None]
) -> None:
    assert ground(said, said, quantity, unit, name=name) == expected
