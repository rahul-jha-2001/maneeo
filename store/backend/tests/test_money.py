import pytest

from src.shared.money import price_for_base_quantity


def test_calculates_proportional_loose_sale_price() -> None:
    assert (
        price_for_base_quantity(
            base_quantity=500,
            price_paise=5300,
            priced_base_quantity=1000,
        )
        == 2650
    )


def test_rounds_half_paise_upward() -> None:
    assert (
        price_for_base_quantity(
            base_quantity=1,
            price_paise=1,
            priced_base_quantity=2,
        )
        == 1
    )


def test_whole_unit_price() -> None:
    assert (
        price_for_base_quantity(
            base_quantity=2,
            price_paise=1000,
            priced_base_quantity=1,
        )
        == 2000
    )


def test_rejects_non_positive_quantity() -> None:
    with pytest.raises(ValueError, match="base_quantity must be positive"):
        price_for_base_quantity(
            base_quantity=0,
            price_paise=1000,
            priced_base_quantity=1,
        )


def test_rejects_negative_price() -> None:
    with pytest.raises(ValueError, match="price_paise must not be negative"):
        price_for_base_quantity(
            base_quantity=1,
            price_paise=-1,
            priced_base_quantity=1,
        )


def test_rejects_non_positive_priced_base_quantity() -> None:
    with pytest.raises(ValueError, match="priced_base_quantity must be positive"):
        price_for_base_quantity(
            base_quantity=1,
            price_paise=1000,
            priced_base_quantity=0,
        )
