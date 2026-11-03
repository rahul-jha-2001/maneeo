from typing import Any

from src.agent.cart import CartLine, describe_line, line_total
from src.agent.catalog_view import ProductView
from src.agent.messages import Button, Buttons, ListMessage, Row

MAX_OPTION_ROWS = 10


def money(paise: int) -> str:
    rupees, rem = divmod(paise, 100)
    return f"₹{rupees}" if rem == 0 else f"₹{rupees}.{rem:02d}"


def greeting(store_name: str, customer_name: str | None) -> Buttons:
    if customer_name is None:
        return Buttons(
            f"Welcome to {store_name}! What would you like to do?",
            (Button("order", "Order"),),
        )
    return Buttons(
        f"Hello {customer_name}, welcome to {store_name}! What would you like to do?",
        (
            Button("order", "Order"),
            Button("past_orders", "Past orders"),
            Button("track_order", "Track order"),
        ),
    )


def price_range(product: ProductView) -> str:
    prices = [o.price_paise for o in product.options]
    low, high = min(prices), max(prices)
    return money(low) if low == high else f"{money(low)} – {money(high)}"


def product_list(query: str, products: list[ProductView]) -> ListMessage:
    rows = [Row(f"p:{p.id}", p.name[:24], price_range(p)) for p in products]
    rows.append(Row("none", "None of these"))
    return ListMessage(
        f"I found a few matches for “{query}”. Which one do you want? "
        "Pick from the list, or type the name again.",
        "Choose item",
        tuple(rows),
    )


def not_found(query: str, suggestions: tuple[ProductView, ...]) -> ListMessage | Buttons:
    """Ask the customer to retype an item we could not find, offering close matches."""
    if suggestions:
        rows = [Row(f"p:{p.id}", p.name[:24], price_range(p)) for p in suggestions]
        rows.append(Row("skip", "Skip this item"))
        return ListMessage(
            f"I couldn't find “{query}”. Did you mean one of these? You can also type it again.",
            "See suggestions",
            tuple(rows),
        )
    return Buttons(
        f"I couldn't find “{query}” in this store. Please type it again, "
        "for example with the brand name, or skip it.",
        (Button("skip", "Skip this item"),),
    )


def option_list(product: ProductView) -> ListMessage:
    rows = tuple(
        Row(f"o:{o.id}", o.label[:24], money(o.price_paise))
        for o in product.options[:MAX_OPTION_ROWS]
    )
    return ListMessage(f"Which size of {product.name}?", "Choose size", rows)


def basket_review(basket: list[dict[str, Any]]) -> Buttons:
    lines = [
        f"{ln['quantity']} × {ln['name']} ({ln['option_label']}) — "
        f"{money(ln['unit_price_paise'] * ln['quantity'])}"
        for ln in basket
    ]
    total = sum(ln["unit_price_paise"] * ln["quantity"] for ln in basket)
    body = "Your basket:\n" + "\n".join(lines) + f"\n\nTotal: {money(total)}"
    return Buttons(body, (Button("confirm", "Confirm"), Button("add_more", "Add more")))


def cart_view(cart: list[CartLine], last: int | None) -> Buttons:
    """The cart after a change: numbered lines, the total, and Place order."""
    if not cart:
        return Buttons("Aapka cart khali hai. Kya chahiye?", (Button("add_more", "Kuch aur"),))
    lines = [
        f"{line.line}. {line.name}: {describe_line(line)} = {money(line_total(line))}"
        + ("  ← abhi" if line.line == last else "")
        for line in cart
    ]
    total = sum(line_total(line) for line in cart)
    body = "Aapka cart:\n" + "\n".join(lines) + f"\n\nTotal: {money(total)}"
    return Buttons(body, (Button("place_order", "Place order"), Button("add_more", "Kuch aur")))
