from decimal import Decimal
from uuid import uuid4

import pytest

from src.agent.amounts import Amount, Fit, FitChoice, describe, fit_amount, read_amount
from src.agent.catalog_view import OptionView, ProductView

RICE = ProductView(
    uuid4(),
    "Basmati Rice",
    True,
    (
        OptionView(uuid4(), "1 kg", 9000, "fixed", 1000, 1000),
        OptionView(uuid4(), "5 kg", 42000, "fixed", 5000, 5000),
    ),
    base_unit="gram",
)
LOOSE_SUGAR = ProductView(
    uuid4(),
    "Sugar",
    True,
    (OptionView(uuid4(), "per kg", 4500, "measured", 1000, 1000),),
    base_unit="gram",
)
MAGGI = ProductView(
    uuid4(),
    "Maggi",
    True,
    (OptionView(uuid4(), "1 packet", 1400, "fixed", 1, 1),),
    base_unit="piece",
)


def test_measured_takes_the_exact_amount() -> None:
    assert fit_amount(LOOSE_SUGAR, Amount(Decimal(700), "g")) == Fit(LOOSE_SUGAR.options[0], 700)


def test_weight_that_is_whole_packs_picks_that_many() -> None:
    assert fit_amount(RICE, Amount(Decimal(2), "kg")) == Fit(RICE.options[0], 2000)


def test_exact_single_pack_is_preferred() -> None:
    assert fit_amount(RICE, Amount(Decimal(5), "kg")) == Fit(RICE.options[1], 5000)


def test_weight_that_does_not_fit_offers_floor_and_ceil_of_smallest_pack() -> None:
    choice = fit_amount(RICE, Amount(Decimal(700), "g"))
    assert isinstance(choice, FitChoice)
    assert [c.base_quantity for c in choice.choices] == [1000]  # floor is 0 packs, so only ceil


def test_unit_that_does_not_fit_the_product_asks() -> None:
    assert isinstance(fit_amount(RICE, Amount(Decimal(2), "l")), FitChoice)
    assert isinstance(fit_amount(MAGGI, Amount(Decimal(500), "g")), FitChoice)


def test_count_with_several_pack_sizes_needs_the_size_question() -> None:
    assert fit_amount(RICE, Amount(Decimal(2), None)) is None
    assert fit_amount(RICE, Amount(Decimal(2), "pc"), RICE.options[0]) == Fit(RICE.options[0], 2000)


def test_count_with_one_pack_size_is_that_many_packs() -> None:
    assert fit_amount(MAGGI, Amount(Decimal(3), None)) == Fit(MAGGI.options[0], 3)


def test_describe() -> None:
    assert describe(RICE.options[0], "gram", 2000) == "2 × 1 kg"
    assert describe(LOOSE_SUGAR.options[0], "gram", 1500) == "1.5 kg"
    assert describe(LOOSE_SUGAR.options[0], "gram", 700) == "700 g"


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("2 kg", Amount(Decimal(2), "kg")),
        ("aadha kilo", Amount(Decimal("0.5"), "kg")),
        ("आधा किलो", Amount(Decimal("0.5"), "kg")),
        ("२ पैकेट", Amount(Decimal(2), "pc")),
        ("3", Amount(Decimal(3), None)),
        ("paune do kilo", Amount(Decimal("1.75"), "kg")),
    ],
)
def test_read_amount(text: str, expected: Amount) -> None:
    assert read_amount(text) == expected


def test_read_amount_rejects_text_without_one_clear_amount() -> None:
    assert read_amount("pata nahi") is None
    assert read_amount("2 ya 3 kilo") is None


def test_read_amount_counts_dozens_in_full() -> None:
    assert read_amount("1 dozen") == Amount(Decimal(12), "pc")
    assert read_amount("do darjan") == Amount(Decimal(24), "pc")
