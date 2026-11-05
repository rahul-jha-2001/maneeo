from uuid import uuid4

from maneeo_bot.agent.amounts import Fit
from maneeo_bot.agent.cart import (
    CartLine,
    add_line,
    change_quantity,
    describe_line,
    for_parser,
    line_total,
    lines_for,
    remove_line,
    set_quantity,
)
from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.presenters import cart_view
from maneeo_bot.money import price_for_base_quantity

LOOSE = OptionView(uuid4(), "per kg", 4500, "measured", 1000, 1000)
SUGAR = ProductView(uuid4(), "Sugar", True, (LOOSE,), base_unit="gram")
PACK = OptionView(uuid4(), "1 kg", 9000, "fixed", 1000, 1000)
RICE = ProductView(uuid4(), "Basmati Rice", True, (PACK,), base_unit="gram")


def _two_lines() -> list[CartLine]:
    cart, _ = add_line([], SUGAR, Fit(LOOSE, 500))
    cart, _ = add_line(cart, RICE, Fit(PACK, 2000))
    return cart


def test_add_numbers_lines_from_one() -> None:
    cart, first = add_line([], SUGAR, Fit(LOOSE, 500))
    cart, second = add_line(cart, RICE, Fit(PACK, 2000))
    assert (first, second) == (1, 2)
    assert [line.line for line in cart] == [1, 2]


def test_line_numbers_are_not_reused_after_a_remove() -> None:
    cart = remove_line(_two_lines(), 1)
    _, number = add_line(cart, SUGAR, Fit(LOOSE, 100))
    assert number == 3


def test_increase_and_decrease_keep_base_units() -> None:
    cart, n = add_line([], SUGAR, Fit(LOOSE, 1000))
    cart = change_quantity(cart, n, 500)
    assert cart[0].base_quantity == 1500
    cart = change_quantity(cart, n, -250)
    assert cart[0].base_quantity == 1250


def test_decrease_to_zero_or_below_removes_the_line() -> None:
    cart, n = add_line([], SUGAR, Fit(LOOSE, 1000))
    assert change_quantity(cart, n, -1000) == []
    assert change_quantity(cart, n, -2000) == []


def test_set_replaces_the_amount() -> None:
    cart, n = add_line([], RICE, Fit(PACK, 1000))
    assert set_quantity(cart, n, 3000)[0].base_quantity == 3000


def test_changes_do_not_mutate_the_input() -> None:
    cart = _two_lines()
    set_quantity(cart, 1, 9999)
    remove_line(cart, 2)
    assert [line.base_quantity for line in cart] == [500, 2000]


def test_remove_and_lines_for() -> None:
    cart = _two_lines()
    assert [line.name for line in remove_line(cart, 1)] == ["Basmati Rice"]
    assert [line.line for line in lines_for(cart, str(RICE.id))] == [2]


def test_line_total_uses_billing_rounding() -> None:
    line = CartLine(1, "p", "o", "Sugar", "per kg", "measured", "gram", 1000, 4500, 1000, 333)
    expected = price_for_base_quantity(
        base_quantity=333, price_paise=4500, priced_base_quantity=1000
    )
    assert line_total(line) == expected


def test_pack_line_total_is_price_per_pack() -> None:
    cart, _ = add_line([], RICE, Fit(PACK, 2000))
    assert line_total(cart[0]) == 18000


def test_dict_round_trip() -> None:
    for line in _two_lines():
        assert CartLine.from_dict(line.to_dict()) == line


def test_describe_line() -> None:
    assert [describe_line(line) for line in _two_lines()] == ["500 g", "2 × 1 kg"]


def test_for_parser_marks_the_last_line() -> None:
    rows = for_parser(_two_lines(), last=2)
    assert [r["last"] for r in rows] == [False, True]
    assert rows[1] == {
        "line": 2,
        "name": "Basmati Rice",
        "option": "1 kg",
        "amount": "2 × 1 kg",
        "last": True,
    }


def test_cart_view_shows_numbered_lines_total_and_place_order() -> None:
    view = cart_view(_two_lines(), last=None)
    assert "1." in view.body and "2." in view.body and "Total" in view.body
    assert [b.id for b in view.buttons] == ["place_order", "add_more"]


def test_empty_cart_view_has_no_place_order() -> None:
    view = cart_view([], None)
    assert all(b.id != "place_order" for b in view.buttons)
    assert view.buttons  # WhatsApp needs at least one button
