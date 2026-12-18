import pytest

from src.shared.money import parse_rupees_to_paise


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("₹1,250.00", 125000),
        ("Rs. 12.5", 1250),
        ("Rs 100", 10000),
        ("0.005", 1),
        ("0", 0),
    ],
)
def test_parse_rupees(raw: str, expected: int) -> None:
    assert parse_rupees_to_paise(raw) == expected


@pytest.mark.parametrize("raw", ["-3", "abc", "", "   ", "₹-10.50"])
def test_parse_rupees_invalid(raw: str) -> None:
    with pytest.raises(ValueError):
        parse_rupees_to_paise(raw)
