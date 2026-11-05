from maneeo_bot.agent.amounts import Fit, FitChoice, describe, format_base
from maneeo_bot.agent.cart import CartLine, describe_line, line_total
from maneeo_bot.agent.catalog_view import ProductView
from maneeo_bot.agent.messages import Button, Buttons, ListMessage, Row, Text
from maneeo_bot.api_types import BotOrder

MAX_OPTION_ROWS = 10


def money(paise: int) -> str:
    rupees, rem = divmod(paise, 100)
    return f"₹{rupees}" if rem == 0 else f"₹{rupees}.{rem:02d}"


def greeting(store_name: str, customer_name: str | None) -> Buttons:
    """The opening (the user's wording), with the menu buttons."""
    hello = f"Hello {customer_name}, this is" if customer_name else "Hello, this is"
    body = f"{hello} {store_name}. Aap kya order karna chahenge?"
    return Buttons(
        body,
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


def amount_question(product: ProductView) -> Buttons:
    """Ask how much, with a way out. Packs-only products are asked as a count."""
    packs = [o for o in product.options if o.kind == "fixed"]
    if len(product.options) == 1 and packs:
        body = f"Kitne packet {product.name}? ({packs[0].label} ka pack)"
    else:
        examples = {"gram": ["1 kg", "500 g"], "millilitre": ["1 litre", "500 ml"]}.get(
            product.base_unit, ["2"]
        )
        if packs and product.base_unit != "piece":
            examples.append("2 packet")
        shown = (
            examples[0] if len(examples) == 1 else f"{', '.join(examples[:-1])} ya {examples[-1]}"
        )
        body = f"Kitna {product.name}? Jaise {shown}."
    return Buttons(body, (Button("skip", "Skip"),))


def fit_choice(product: ProductView, choice: FitChoice) -> Buttons | Text:
    """The amount does not fit what the shop sells: offer the nearest packs, or explain."""
    if choice.reason == "unit" or not choice.choices:
        sold = ", ".join(o.label for o in product.options)
        return Text(f"{product.name} aise milta hai: {sold}.")
    buttons = [
        Button(
            f"fit:{c.option.id}:{c.base_quantity}",
            describe(c.option, product.base_unit, c.base_quantity)[:20],
        )
        for c in choice.choices[:2]
    ]
    buttons.append(Button("skip", "Skip"))
    return Buttons(f"{product.name}: itna ka pack nahi hai. Kaunsa chahiye?", tuple(buttons))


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


def which_line(lines: list[CartLine]) -> ListMessage:
    """Ask which cart line a change is for."""
    rows = tuple(Row(f"l:{line.line}", line.name[:24], describe_line(line)) for line in lines[:9])
    return ListMessage(
        "Cart mein kaunsi line badalni hai?", "Choose line", (*rows, Row("none", "Kuch nahi"))
    )


def _fit_title(text: str) -> str:
    return text if len(text) <= 20 else text[:19] + "…"


def duplicate_add(existing: CartLine, fit: Fit) -> Buttons:
    """The product is already in the cart: replace its amount, add to it, or skip."""
    have = format_base(existing.base_quantity, existing.base_unit)
    new = format_base(fit.base_quantity, existing.base_unit)
    total = format_base(existing.base_quantity + fit.base_quantity, existing.base_unit)
    return Buttons(
        f"Cart mein {have} {existing.name} hai.",
        (
            Button("dup:set", _fit_title(f"{new} kar do")),
            Button("dup:add", _fit_title(f"Aur {new}, total {total}")),
            Button("skip", "Skip"),
        ),
    )


def capped(product: ProductView, available_base_quantity: int) -> Buttons:
    """The shop has less than the customer asked for: take what is there, or skip."""
    amount = format_base(available_base_quantity, product.base_unit)
    return Buttons(
        f"{product.name} sirf {amount} available hai",
        (
            Button("cap_ok", _fit_title(f"{amount} le lo")),
            Button("skip", "Skip"),
        ),
    )


def fulfilment_question() -> Buttons:
    return Buttons(
        "Pickup chahiye ya delivery?",
        (Button("pickup", "Pickup"), Button("delivery", "Delivery")),
    )


def address_question(last_address: str | None) -> Buttons | Text:
    if last_address:
        return Buttons(
            f"Delivery address?\nPichla address: {last_address}\nYa naya address type karein.",
            (Button("same_address", "Same address"),),
        )
    return Text("Delivery address bhejiye (ghar/flat, area).")


def order_summary(
    cart: list[CartLine],
    changed: dict[str, int],
    fulfilment: str,
    address: str | None,
) -> Buttons:
    """The last look before placing: lines, changed prices, total, how it is handed over."""
    rows = []
    for line in cart:
        now = line_total(line)
        old = changed.get(str(line.line))
        price = f"{money(old)} → {money(now)}" if old is not None and old != now else money(now)
        rows.append(f"{line.line}. {line.name}: {describe_line(line)} = {price}")
    total = sum(line_total(line) for line in cart)
    where = f"Delivery: {address}" if fulfilment == "delivery" else "Pickup"
    body = "Order summary:\n" + "\n".join(rows)
    payment = "Cash on delivery" if fulfilment == "delivery" else "Payment: shop par cash/UPI"
    body += f"\n\nTotal: {money(total)}\n{where}\n{payment}"
    return Buttons(body, (Button("confirm", "Confirm"), Button("change", "Change")))


_STATUS_LABELS = {
    "placed": "Shop confirm karegi",
    "accepted": "Confirm ho gaya",
    "packed": "Pack ho gaya",
    "out_for_delivery": "Raste mein hai",
    "ready_for_pickup": "Pickup ke liye ready",
    "completed": "Mil gaya",
    # Not in the plan's table, but the backend has them and past orders include them.
    "declined": "Shop ne decline kiya",
    "cancelled": "Cancel ho gaya",
    "returned": "Wapas aa gaya",
}


def order_status_list(orders: list[BotOrder], *, past: bool) -> Text:
    if not orders:
        return Text("Abhi tak koi order nahi." if past else "Koi open order nahi hai.")
    lines = []
    for order in orders:
        total = (
            order.bill_total_paise
            if order.bill_total_paise is not None
            else order.placed_total_paise
        )
        label = _STATUS_LABELS.get(order.status, order.status)
        lines.append(f"#{order.number} · {label} · {money(total)}")
    return Text(("Pichhle orders:\n" if past else "Aapke open orders:\n") + "\n".join(lines))
