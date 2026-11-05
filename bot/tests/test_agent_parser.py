from decimal import Decimal

from maneeo_bot.agent.parser import ParsedItem, parse_order_text


def test_single_item_without_quantity() -> None:
    assert parse_order_text("basmati rice") == [ParsedItem("basmati rice", None, None)]


def test_leading_quantity_and_unit() -> None:
    assert parse_order_text("2 kg rice") == [ParsedItem("rice", Decimal("2"), "kg")]


def test_trailing_quantity_and_unit() -> None:
    assert parse_order_text("rice 500g") == [ParsedItem("rice", Decimal("500"), "g")]


def test_count_without_unit() -> None:
    assert parse_order_text("3 parle-g") == [ParsedItem("parle-g", Decimal("3"), None)]


def test_list_split_on_commas_newlines_and_and() -> None:
    items = parse_order_text("2 kg rice, 1 litre oil\n3 parle-g and salt")
    assert [i.text for i in items] == ["rice", "oil", "parle-g", "salt"]
    assert items[1].unit == "l"


def test_decimal_and_of() -> None:
    assert parse_order_text("1.5 kg of sugar") == [ParsedItem("sugar", Decimal("1.5"), "kg")]


def test_blank_and_noise_ignored() -> None:
    assert parse_order_text("  ,\n ") == []
