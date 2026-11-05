import pytest

from maneeo_bot.money import price_for_base_quantity


@pytest.mark.parametrize(
    "q,p,pq,expected",
    [(1500, 15000, 1000, 22500), (333, 4500, 1000, 1499), (1, 1, 2, 1), (2, 5000, 1, 10000)],
)
def test_price_matches_backend_cases(q: int, p: int, pq: int, expected: int) -> None:
    assert (
        price_for_base_quantity(base_quantity=q, price_paise=p, priced_base_quantity=pq) == expected
    )


def test_rejects_bad_values() -> None:
    with pytest.raises(ValueError):
        price_for_base_quantity(base_quantity=0, price_paise=1, priced_base_quantity=1)
    with pytest.raises(ValueError):
        price_for_base_quantity(base_quantity=1, price_paise=-1, priced_base_quantity=1)
    with pytest.raises(ValueError):
        price_for_base_quantity(base_quantity=1, price_paise=1, priced_base_quantity=0)
