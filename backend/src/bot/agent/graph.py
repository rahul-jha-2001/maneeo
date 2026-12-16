import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field, replace
from decimal import Decimal
from typing import Any, TypedDict

from langgraph.graph import END, START, StateGraph
from langgraph.runtime import Runtime
from langgraph.types import Command, interrupt

from src.bot.agent.amounts import Amount, Fit, FitChoice, doubtful_pick, fit_amount, read_amount
from src.bot.agent.cart import (
    CartLine,
    add_line,
    change_quantity,
    for_parser,
    line_total,
    lines_for,
    remove_line,
    set_quantity,
)
from src.bot.agent.catalog_view import OptionView, ProductView
from src.bot.agent.grounding import is_amount_word, tokens
from src.bot.agent.llm_understand import AiUnavailable, is_question
from src.bot.agent.matcher import MAX_CANDIDATES, MatchResult, match_product, search, suggest
from src.bot.agent.messages import Outgoing, Text, encode
from src.bot.agent.parser import ParsedItem, parse_order_text
from src.bot.agent.presenters import (
    address_question,
    amount_question,
    browse_list,
    capped,
    cart_view,
    confirm_pick,
    duplicate_add,
    fit_choice,
    fulfilment_question,
    greeting,
    not_found,
    not_sold,
    option_list,
    order_status_list,
    order_summary,
    out_of_stock,
    product_list,
    which_line,
)
from src.bot.agent.types import Incoming
from src.bot.retail.port import OrderTotalChanged, RetailPort, RetailRefused, RetailUnavailable
from src.bot.retail.schemas import BotPlaceOrderLine, BotPlaceOrderRequest

_DEFAULT_PROMPT = "What would you like to order? Send items one by one or all at once."
_RETRY_PROMPT = "Please tell me what you'd like, for example “2 kg rice, 1 litre oil”."
_EMPTY_PROMPT = "Aapka cart khali hai. Kya chahiye?"
_MORE_PROMPT = "Aur kya chahiye?"
_NOT_READ = "Samajh nahi aaya. Item ka naam aur amount bhejiye, jaise “2 kg chawal”."
# The model is down: no order is guessed from spelling, the customer is told plainly.
AI_DOWN = "WhatsApp par order abhi band hai. Thodi der baad phir try karein."
_BACKEND_DOWN = "Abhi system mein dikkat hai, thodi der baad try karein"
_ORDER_REFUSED = "Ye order abhi place nahi ho saka, cart dobara dekhiye."
_WHAT_LOOKING_FOR = "Kya dhoondh rahe hain? Naam likhiye, jaise biscuit, dal ya tel."
_MAX_RETYPES = 2  # after this many unsuccessful retypes an item is skipped


async def _plain_understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
    return parse_order_text(text)


@dataclass(frozen=True)
class AgentContext:
    """Per-call inputs. Passed as runtime context so they never enter the checkpoint."""

    store_name: str
    customer_name: str | None  # None means a first-time customer
    catalogue: list[ProductView]
    # (customer message, cart as for_parser shows it) -> parsed items
    understand: Callable[[str, list[dict[str, Any]]], Awaitable[list[ParsedItem]]] = field(
        default=_plain_understand
    )
    phone: str = ""
    orders: RetailPort | None = None
    last_delivery_address: str | None = None
    conversation_id: uuid.UUID | None = None
    whatsapp_connection_id: uuid.UUID | None = None


class AgentState(TypedDict, total=False):
    cart: list[dict[str, Any]]  # CartLine.to_dict(); JSON-only so any checkpointer can store it
    last_line: int | None  # the line added or changed most recently ("isko", "ek aur")
    queue: list[dict[str, Any]]
    out: list[dict[str, Any]]  # replies to send before the next question
    prompt: str
    opening: dict[str, Any] | None  # the message that started this conversation
    pending_text: str  # the customer's latest item message, read once by read_items
    fulfilment: str  # "pickup" | "delivery"
    address: str | None
    order_name: str | None
    place_key: str  # idempotency key, made in summary so it survives confirm re-running
    expected_total: int  # paise the customer was shown
    changed: dict[str, int]  # cart line -> the total it had before re-pricing
    placed_number: int
    pending_reply: str  # a button the customer already tapped, answered by the next question


Rt = Runtime[AgentContext]


def _ask(pre: list[dict[str, Any]], *msgs: Outgoing) -> Incoming:
    """Send replies and wait for the customer's next message."""
    raw = interrupt([*pre, *(encode(m) for m in msgs)])
    return Incoming(kind=raw["kind"], text=raw.get("text", ""), id=raw.get("id", ""))


def _cart(state: AgentState) -> list[CartLine]:
    return [CartLine.from_dict(d) for d in state.get("cart", [])]


def item_dict(item: ParsedItem) -> dict[str, Any]:
    return {
        "text": item.text,
        "quantity": str(item.quantity) if item.quantity is not None else None,
        "unit": item.unit,
        "action": item.action,
        "line": item.line,
        "product_id": item.product_id,
        "option_id": item.option_id,
        "matches": list(item.matches),
        "checked": item.checked,
    }


def _amount(item: dict[str, Any]) -> Amount | None:
    """The amount the customer wrote, or None ("kilo wala atta" names a unit but no amount)."""
    if item.get("quantity") is None:
        return None
    return Amount(Decimal(item["quantity"]), item.get("unit"))


async def greet(state: AgentState, runtime: Rt) -> Command[Any]:
    ctx = runtime.context
    reply = _ask(state.get("out", []), greeting(ctx.store_name, ctx.customer_name))
    if reply.id == "order":
        return Command(update={"out": [], "prompt": _DEFAULT_PROMPT}, goto="ask_items")
    if reply.id in ("past_orders", "track_order"):
        if ctx.orders is None:
            soon = [encode(Text("That's coming soon. For now you can place a new order."))]
            return Command(update={"out": soon}, goto="greet")
        past = reply.id == "past_orders"
        try:
            orders = await ctx.orders.customer_orders(ctx.phone, "past" if past else "open")
        except RetailUnavailable:
            return Command(update={"out": [encode(Text(_BACKEND_DOWN))]}, goto="greet")
        return Command(update={"out": [encode(order_status_list(orders, past=past))]}, goto="greet")
    if reply.kind == "text" and reply.text.strip():
        # "mujhe biscuit chahiye" typed at the menu: read it like a first message
        opening = {"kind": "text", "text": reply.text}
        return Command(update={"out": [], "opening": opening}, goto="start")
    return Command(update={"out": []}, goto="greet")


async def start(state: AgentState, runtime: Rt) -> Command[Any]:
    """Skip the menu when the very first message already lists products.

    It must name at least one catalogue product, so "hi" (or a fallback parse of it)
    still gets the menu. No interrupt here, so the model is called exactly once.
    """
    ctx = runtime.context
    opening = state.get("opening") or {}
    text = opening.get("text", "") if opening.get("kind") == "text" else ""
    if text.strip():
        try:
            items = await ctx.understand(text, [])
        except AiUnavailable:
            sorry = [encode(Text(AI_DOWN))]
            return Command(update={"opening": None, "out": sorry}, goto="greet")
        asks = any(i.action == "ask" for i in items)  # "ande hai?" gets an answer, sold or not
        # An item the model checked against the catalogue is answered even when the shop
        # does not sell it ("1 kg aloo" -> not sold), rather than showing the menu.
        if asks or any(
            i.checked or match_product(i.text, ctx.catalogue).kind != "none" for i in items
        ):
            hello = (
                [encode(Text(f"Hello {ctx.customer_name}! Let me check your list."))]
                if ctx.customer_name
                else []
            )
            update: AgentState = {
                "opening": None,
                "out": hello,
                "queue": [item_dict(i) for i in items],
            }
            return Command(update=update, goto="resolve")
    if state.get("cart"):  # a returned order seeded the cart: show it, not the menu
        reply_id = opening.get("id", "") if opening.get("kind") == "reply" else ""
        first = reply_id if reply_id in ("place_order", "add_more") else ""
        return Command(update={"opening": None, "pending_reply": first}, goto="cart_view")
    return Command(update={"opening": None}, goto="greet")


def ask_items(state: AgentState, runtime: Rt) -> Command[Any]:
    reply = _ask(state.get("out", []), Text(state.get("prompt", _DEFAULT_PROMPT)))
    while reply.kind != "text" or not reply.text.strip():
        reply = _ask([], Text("Please type the items you'd like."))
    return Command(update={"out": [], "pending_text": reply.text}, goto="read_items")


async def read_items(state: AgentState, runtime: Rt) -> Command[Any]:
    """Read the customer's message once. Kept apart from ask_items because a node
    re-runs from the top on every resume, which would repeat the model call."""
    cart = for_parser(_cart(state), state.get("last_line"))
    try:
        items = await runtime.context.understand(state.get("pending_text", ""), cart)
    except AiUnavailable:  # the model could not read it: change nothing
        sorry = [encode(Text(AI_DOWN))]
        if state.get("queue"):  # a question was interrupted: ask it again
            return Command(update={"pending_text": "", "out": sorry}, goto="resolve")
        if state.get("cart"):
            return Command(update={"pending_text": "", "out": sorry}, goto="cart_view")
        return Command(
            update={"pending_text": "", "out": sorry, "prompt": _DEFAULT_PROMPT},
            goto="ask_items",
        )
    pending = list(state.get("queue", []))
    if pending:  # a question was interrupted: the new items go after it
        new = [item_dict(i) for i in items]
        return Command(update={"pending_text": "", "queue": pending + new}, goto="resolve")
    if not items:
        asked = is_question(state.get("pending_text", ""))  # "kya kya milta hai"
        if state.get("cart"):
            reply = _WHAT_LOOKING_FOR if asked else _NOT_READ
            return Command(
                update={"pending_text": "", "out": [encode(Text(reply))]}, goto="cart_view"
            )
        prompt = _WHAT_LOOKING_FOR if asked else _RETRY_PROMPT
        return Command(update={"pending_text": "", "prompt": prompt}, goto="ask_items")
    return Command(
        update={"pending_text": "", "queue": [item_dict(i) for i in items]}, goto="resolve"
    )


class _NewMessage(Exception):
    """A typed reply that is a new request, not an answer to the pending question."""

    def __init__(self, text: str, answered: bool = False) -> None:
        super().__init__(text)
        self.text = text
        self.answered = answered  # the interrupted item is done: do not ask it again


class _OutOfStock(Exception):
    """The catalogue is out of stock (or a whole pack does not fit what is left)."""

    def __init__(self, product: ProductView) -> None:
        super().__init__(product.name)
        self.product = product


def _capped_fit(option: OptionView, room: int) -> Fit | None:
    """The most of this option that fits in ``room`` base units; for packs only whole packs.

    Returns None when not even one pack (or nothing loose) fits.
    """
    if option.kind == "measured":
        return Fit(option, room) if room > 0 else None
    packs = room // option.base_units_per_input_unit
    return Fit(option, packs * option.base_units_per_input_unit) if packs > 0 else None


def _check_cap(
    pre: list[dict[str, Any]],
    product: ProductView,
    option: OptionView,
    fit: Fit,
    cart: list[CartLine],
    already: int,
) -> tuple[Fit | None, list[dict[str, Any]]]:
    """Cap ``fit`` to the stock left next to ``already`` (what else of the product stays in
    the cart, over all its lines).

    Returns (fit to use, replies) — fit is None and the cart unchanged when the
    customer skips.
    """
    available = product.available_base_quantity
    if available is None:
        return fit, pre
    room = available - already
    if fit.base_quantity <= room:
        return fit, pre
    capped_to = _capped_fit(option, room)
    if capped_to is None:
        raise _OutOfStock(product)
    msg = capped(product, capped_to, more=already > 0)
    reply = _ask(pre, msg)
    while reply.id not in ("cap_ok", "skip"):
        _typed(reply)
        reply = _ask([], msg)
    if reply.id == "skip":
        return None, []
    return capped_to, []


def _typed(reply: Incoming) -> None:
    """Typed text at a buttons-only question is a new message."""
    if reply.kind == "text" and reply.text.strip():
        raise _NewMessage(reply.text)


def _names_other_product(text: str, catalogue: list[ProductView], asked: ProductView) -> bool:
    """The reply names some catalogue product other than the one being asked about.

    Amount words are left out first: "2" or "500 g" names nothing, even in a shop whose
    product names hold numbers ("Aloo Sev 22 g")."""
    words = [w for w in tokens(text) if not is_amount_word(w)]
    if not words:
        return False
    match = match_product(" ".join(words), catalogue)
    return match.kind != "none" and all(p.id != asked.id for p in match.candidates)


def _pick_product(
    pre: list[dict[str, Any]],
    query: str,
    catalogue: list[ProductView],
    first: MatchResult | None = None,
) -> tuple[ProductView | None, list[dict[str, Any]], Amount | None]:
    """Find the product the customer means, asking them to pick or retype when unsure.

    Returns the product (``None`` if skipped), any replies still to be sent, and an
    amount typed with a retype ("basmati 1 kg"). Deterministic, so it is safe to replay
    when the node resumes. A typed reply that is a new request (another product, or an
    amount without one of the offered products) raises _NewMessage. ``first`` is the
    model's answer for the customer's own words; a typed retype is matched by name.
    """
    out = list(pre)
    text, retypes, typed_amount = query, 0, None
    while True:
        result = first if first is not None else match_product(text, catalogue)
        first = None
        available = [p for p in result.candidates if p.in_stock]
        if result.kind != "none" and not available:
            out.append(encode(Text(out_of_stock(result.candidates[0].name))))
            return None, out, None
        if result.kind == "direct":
            return available[0], out, typed_amount
        if result.kind == "ambiguous":
            msg: Outgoing = product_list(text, available)
            valid = {f"p:{p.id}": p for p in available}
        else:
            if retypes >= _MAX_RETYPES:
                out.append(
                    encode(Text(f"Sorry, I still couldn't find “{query}”. Skipping it for now."))
                )
                return None, out, None
            suggestions = suggest(text, catalogue)
            msg = not_found(text, suggestions)
            valid = {f"p:{p.id}": p for p in suggestions}
        reply = _ask(out, msg)
        out = []
        while reply.kind == "reply" and reply.id not in valid and reply.id not in ("none", "skip"):
            reply = _ask([], Text("Please pick one of the options, or type the name again."), msg)
        if reply.kind == "reply":
            return valid.get(reply.id), out, None
        amount = read_amount(reply.text)
        retype = reply.text
        if amount is not None and len(named := parse_order_text(reply.text)) == 1:
            retype = named[0].text  # match "basmati", not "basmati 1 kg"
        retyped = match_product(retype, catalogue)
        offered = {p.id for p in valid.values()}
        names_offered = retyped.kind != "none" and bool(
            offered & {p.id for p in retyped.candidates}
        )
        if amount is not None and not names_offered:  # "1 kg sugar bhi": a new item
            raise _NewMessage(reply.text)
        if result.kind == "ambiguous" and retyped.kind != "none" and not names_offered:
            raise _NewMessage(reply.text)  # names a different product
        if amount is not None:
            typed_amount = amount  # "basmati 1 kg": the answer, and how much
        text, retypes = retype, retypes + 1


def _pick_option(
    pre: list[dict[str, Any]], product: ProductView, catalogue: list[ProductView]
) -> tuple[OptionView, list[dict[str, Any]]]:
    """Ask which size; a typed answer such as "5 kg" is matched against the labels."""
    if len(product.options) == 1:
        return product.options[0], list(pre)
    msg = option_list(product)
    reply = _ask(pre, msg)
    while True:
        by_id = {f"o:{o.id}": o for o in product.options}
        if reply.kind == "reply" and reply.id in by_id:
            return by_id[reply.id], []
        typed = tokens(reply.text)
        typed_match = [o for o in product.options if tokens(o.label) == typed]
        if reply.kind == "text" and len(typed_match) == 1:
            return typed_match[0], []
        if reply.kind == "text" and _names_other_product(reply.text, catalogue, product):
            raise _NewMessage(reply.text)
        reply = _ask([], Text("Please pick a size from the list."), msg)


def _ask_amount(
    pre: list[dict[str, Any]], product: ProductView, catalogue: list[ProductView]
) -> tuple[Amount | None, list[dict[str, Any]]]:
    """Ask "Kitna?" until a readable amount comes back; Skip gives None."""
    msg = amount_question(product)
    reply = _ask(pre, msg)
    while True:
        if reply.kind == "reply" and reply.id == "skip":
            return None, []
        if reply.kind == "text" and _names_other_product(reply.text, catalogue, product):
            raise _NewMessage(reply.text)  # "2 salt" is a new item, not "2" of this one
        amount = read_amount(reply.text) if reply.kind == "text" else None
        if amount is not None:
            return amount, []
        reply = _ask([], msg)


def _fit(
    pre: list[dict[str, Any]],
    product: ProductView,
    amount: Amount,
    catalogue: list[ProductView],
    option: OptionView | None = None,
) -> tuple[Fit | None, list[dict[str, Any]]]:
    """Map the amount onto what the shop sells (or onto one option), asking when it does
    not fit."""
    out = list(pre)
    while True:
        fit = fit_amount(product, amount, option)
        if fit is None:  # a count, and several pack sizes
            option, out = _pick_option(out, product, catalogue)
            fit = fit_amount(product, amount, option)
        if isinstance(fit, Fit):
            return fit, out
        assert isinstance(fit, FitChoice)
        msg = fit_choice(product, fit)
        if isinstance(msg, Text):  # the unit cannot work for this product: ask again
            out.append(encode(msg))
            asked, out = _ask_amount(out, product, catalogue)
            if asked is None:
                return None, out
            amount = asked
            continue
        valid = {f"fit:{c.option.id}:{c.base_quantity}": c for c in fit.choices}
        reply = _ask(out, msg)
        while reply.id not in valid and reply.id != "skip":
            _typed(reply)
            reply = _ask([], msg)
        return valid.get(reply.id), []


def _line_product(
    line: CartLine, catalogue: list[ProductView]
) -> tuple[ProductView, OptionView] | None:
    for product in catalogue:
        if str(product.id) == line.product_id:
            for option in product.options:
                if str(option.id) == line.option_id:
                    return product, option
    return None


def _pick_line(
    pre: list[dict[str, Any]], lines: list[CartLine], always_ask: bool = False
) -> tuple[CartLine | None, list[dict[str, Any]]]:
    """One line is used as is unless always_ask; several ask which. "Kuch nahi" gives None."""
    if len(lines) == 1 and not always_ask:
        return lines[0], list(pre)
    msg = which_line(lines)
    valid = {f"l:{line.line}": line for line in lines}
    reply = _ask(pre, msg)
    while reply.id not in valid and reply.id != "none":
        _typed(reply)
        reply = _ask([], msg)
    return valid.get(reply.id), []


def _in_cart(item: dict[str, Any], cart: list[CartLine], catalogue: list[ProductView]) -> bool:
    """The item names a product that is in the cart (by catalogue id or by name)."""
    in_cart = {line.product_id for line in cart}
    if item.get("product_id") in in_cart:
        return True
    return (
        match_product(item["text"], [p for p in catalogue if str(p.id) in in_cart]).kind != "none"
    )


def _target_line(
    pre: list[dict[str, Any]],
    item: dict[str, Any],
    cart: list[CartLine],
    catalogue: list[ProductView],
) -> tuple[CartLine | None, bool, list[dict[str, Any]]]:
    """The cart line a change applies to: (line, product found in cart, replies)."""
    in_cart = {line.product_id for line in cart}
    match = match_product(item["text"], [p for p in catalogue if str(p.id) in in_cart])
    named = {str(p.id) for p in match.candidates} if match.kind != "none" else set()
    if item.get("product_id") in in_cart:
        named.add(item["product_id"])  # the model named it by catalogue id
    by_number = {line.line: line for line in cart}
    if item.get("line") in by_number:
        line = by_number[item["line"]]
        if line.product_id in named:
            return line, True, list(pre)
        picked, out = _pick_line(pre, cart, always_ask=True)  # line and name disagree
        return picked, True, out
    lines = [line for line in cart if line.product_id in named]
    if not lines:
        return None, False, list(pre)
    picked, out = _pick_line(pre, lines)
    return picked, True, out


def _change(
    pre: list[dict[str, Any]],
    item: dict[str, Any],
    cart: list[CartLine],
    catalogue: list[ProductView],
    message_adds: bool,
) -> tuple[list[CartLine], int | None, list[dict[str, Any]]]:
    """Apply set / increase / decrease / remove; returns (cart, line touched, replies)."""
    line, found, out = _target_line(pre, item, cart, catalogue)
    action = item["action"]
    if line is None:
        if not found and not (action == "remove" and message_adds):
            out.append(encode(Text(f"{item['text']} cart mein nahi hai.")))
        return cart, None, out
    if action == "remove":
        return remove_line(cart, line.line), None, out
    known = _line_product(line, catalogue)
    if known is None:
        out.append(encode(Text(f"{line.name} ab nahi milta.")))
        return cart, None, out
    product, option = known
    amount = _amount(item)
    if amount is None:
        amount, out = _ask_amount(out, product, catalogue)
        if amount is None:
            return cart, line.line, out
    fit, out = _fit(out, product, amount, catalogue, option)
    if fit is None:
        return cart, line.line, out
    if action != "decrease":
        product_total = sum(entry.base_quantity for entry in lines_for(cart, line.product_id))
        # "set" replaces this line's amount; "increase" adds to everything already there
        already = product_total - line.base_quantity if action == "set" else product_total
        try:
            fit, out = _check_cap(out, product, option, fit, cart, already)
        except _OutOfStock:
            out.append(encode(Text(out_of_stock(product.name))))
            return cart, line.line, out
        if fit is None:
            return cart, line.line, out
    if action == "set":
        cart = set_quantity(cart, line.line, fit.base_quantity)
    elif action == "increase":
        cart = change_quantity(cart, line.line, fit.base_quantity)
    else:
        cart = change_quantity(cart, line.line, -fit.base_quantity)
    still_there = any(entry.line == line.line for entry in cart)
    return cart, (line.line if still_there else None), out


def _add(
    pre: list[dict[str, Any]],
    item: dict[str, Any],
    cart: list[CartLine],
    catalogue: list[ProductView],
) -> tuple[list[CartLine], int | None, list[dict[str, Any]]]:
    """Add a product. The size comes from the amount, or the customer picks it; the size
    already in the cart is never assumed. The same size again asks whether to replace or
    add to that line; another size gets its own line."""
    known = _by_id(item.get("product_id"), catalogue)
    if known is not None:  # the model picked it from the catalogue
        if not known.in_stock:
            return cart, None, [*pre, encode(Text(out_of_stock(known.name)))]
        option = next((o for o in known.options if str(o.id) == item.get("option_id")), None)
        amount = _amount(item)
        out = list(pre)
        if option is None and amount is not None and doubtful_pick(known, amount):
            # "1 kg aloo" read as Aloo Sev 22 g: ask before adding the wrong thing
            msg = confirm_pick(item["text"], known)
            reply = _ask(out, msg)
            while reply.id not in ("pick:yes", "pick:no"):
                _typed(reply)
                reply = _ask([], msg)
            if reply.id == "pick:no":
                return cart, None, [encode(Text(not_sold(item["text"])))]
            out = []
        return _add_product(out, known, amount, cart, catalogue, option)
    first: MatchResult | None = None
    if item.get("checked"):  # the model read it against the catalogue: trust its answer
        picked = (_by_id(i, catalogue) for i in item.get("matches", []))
        candidates = tuple(p for p in picked if p)[:MAX_CANDIDATES]  # a WhatsApp list's rows
        if not candidates:  # it is not sold here; never guess from spelling
            return cart, None, [*pre, encode(Text(not_sold(item["text"])))]
        first = MatchResult("direct" if len(candidates) == 1 else "ambiguous", candidates)
    product, out, typed_amount = _pick_product(pre, item["text"], catalogue, first)
    if product is None:
        return cart, None, out
    return _add_product(out, product, typed_amount or _amount(item), cart, catalogue)


def _by_id(product_id: str | None, catalogue: list[ProductView]) -> ProductView | None:
    return next((p for p in catalogue if str(p.id) == product_id), None) if product_id else None


def _add_product(
    out: list[dict[str, Any]],
    product: ProductView,
    amount: Amount | None,
    cart: list[CartLine],
    catalogue: list[ProductView],
    option: OptionView | None = None,
) -> tuple[list[CartLine], int | None, list[dict[str, Any]]]:
    """Add a known product: ask the amount if there is none, fit it, cap it, add it.

    ``option`` is a size the customer named ("1 kilo wali dal"); otherwise the amount
    or the customer picks it."""
    existing = lines_for(cart, str(product.id))
    if amount is None:
        amount, out = _ask_amount(out, product, catalogue)
        if amount is None:
            return cart, None, out
    fit, out = _fit(out, product, amount, catalogue, option)
    if fit is None:
        return cart, None, out
    try:
        already = sum(line.base_quantity for line in existing)
        fit, out = _check_cap(out, product, fit.option, fit, cart, already)
    except _OutOfStock:
        out.append(encode(Text(out_of_stock(product.name))))
        return cart, None, out
    if fit is None:
        return cart, None, out
    same_size = [line for line in existing if line.option_id == str(fit.option.id)]
    if not same_size:
        cart, number = add_line(cart, product, fit)
        return cart, number, out
    line = same_size[0]
    msg = duplicate_add(line, fit)
    reply = _ask(out, msg)
    while reply.id not in ("dup:set", "dup:add", "skip"):
        _typed(reply)
        reply = _ask([], msg)
    if reply.id == "skip":
        return cart, None, []
    if reply.id == "dup:set":
        return set_quantity(cart, line.line, fit.base_quantity), line.line, []
    return change_quantity(cart, line.line, fit.base_quantity), line.line, []


def _browse(
    pre: list[dict[str, Any]],
    item: dict[str, Any],
    cart: list[CartLine],
    catalogue: list[ProductView],
) -> tuple[list[CartLine], int | None, list[dict[str, Any]]]:
    """A question about what the shop has: list the in-stock matches; a tap adds one.

    Never changes the cart by itself. A typed reply is a new message, and the question is
    not asked again.
    """
    query = item["text"]
    out = list(pre)
    picked = [p for p in (_by_id(i, catalogue) for i in item.get("matches", [])) if p]
    # Products named like the question first; then the model's other matches, which find
    # what names cannot (Oreo for "biscuit") but sometimes add a nearby snack.
    found = list(dict.fromkeys([*search(query, catalogue), *picked]))
    if not found:
        out.append(encode(Text(not_sold(query))))
        return cart, None, out
    in_stock = [p for p in found if p.in_stock]
    if not in_stock:
        name = found[0].name if len(found) == 1 else query
        out.append(encode(Text(out_of_stock(name))))
        return cart, None, out
    shown = in_stock[:MAX_CANDIDATES]
    msg = browse_list(query, shown, more=len(in_stock) > len(shown))
    valid = {f"p:{p.id}": p for p in shown}
    reply = _ask(out, msg)
    while reply.kind == "reply" and reply.id not in valid and reply.id != "none":
        reply = _ask([], Text("List mein se chuniye, ya naam likhiye."), msg)
    if reply.kind == "text":
        raise _NewMessage(reply.text, answered=True)
    if reply.id == "none":
        return cart, None, []
    return _add_product([], valid[reply.id], None, cart, catalogue)


def resolve(state: AgentState, runtime: Rt) -> Command[Any]:
    """Work through queued items, asking one question at a time when unsure."""
    catalogue = runtime.context.catalogue
    cart = _cart(state)
    last = state.get("last_line")
    out = list(state.get("out", []))
    queue = state.get("queue", [])
    message_adds = any(item.get("action", "add") == "add" for item in queue)
    for index, item in enumerate(queue):
        try:
            action = item.get("action", "add")
            if action == "add":
                cart, touched, out = _add(out, item, cart, catalogue)
            elif action == "ask":
                cart, touched, out = _browse(out, item, cart, catalogue)
            elif action in ("set", "increase") and not _in_cart(item, cart, catalogue):
                # "aur 12 ande" read as "more of the last line": a product not in the cart
                # can only be added
                new_item = {**item, "action": "add", "line": None}
                cart, touched, out = _add(out, new_item, cart, catalogue)
            else:
                cart, touched, out = _change(out, item, cart, catalogue, message_adds)
        except _NewMessage as new:
            # Read the new message first; this item (and the rest) is asked again after.
            pending: AgentState = {
                "out": [],
                "queue": queue[index + 1 :] if new.answered else queue[index:],
                "cart": [line.to_dict() for line in cart],
                "last_line": last,
                "pending_text": new.text,
            }
            return Command(update=pending, goto="read_items")
        if touched is not None:
            last = touched
        elif last is not None and not any(line.line == last for line in cart):
            last = None
    update: AgentState = {
        "out": out,
        "queue": [],
        "cart": [line.to_dict() for line in cart],
        "last_line": last,
    }
    if not cart:
        update["prompt"] = _EMPTY_PROMPT
        return Command(update=update, goto="ask_items")
    return Command(update=update, goto="cart_view")


def show_cart(state: AgentState, runtime: Rt) -> Command[Any]:
    """The cart after every change: Place order, add more, or type the next change."""
    cart = _cart(state)
    msg = cart_view(cart, state.get("last_line"))
    first = state.get("pending_reply", "")
    # A tap that opened the thread (returned order) answers this question without asking.
    reply = Incoming("reply", id=first) if first else _ask(state.get("out", []), msg)
    while True:
        if reply.kind == "reply" and reply.id == "place_order" and cart:
            return Command(update={"out": [], "pending_reply": ""}, goto="fulfilment")
        if reply.kind == "reply" and reply.id == "add_more":
            update: AgentState = {"out": [], "prompt": _MORE_PROMPT, "pending_reply": ""}
            return Command(update=update, goto="ask_items")
        if reply.kind == "text" and reply.text.strip():
            update = {"out": [], "pending_text": reply.text, "pending_reply": ""}
            return Command(update=update, goto="read_items")
        reply = _ask([], msg)


def _typed_cart_change(text: str) -> Command[Any]:
    """Text typed where buttons were offered is an order message: read it, show the cart,
    and check out again from there."""
    return Command(update={"out": [], "pending_text": text}, goto="read_items")


def fulfilment(state: AgentState, runtime: Rt) -> Command[Any]:
    msg = fulfilment_question()
    reply = _ask(state.get("out", []), msg)
    while reply.id not in ("pickup", "delivery"):
        if reply.kind == "text" and reply.text.strip():
            return _typed_cart_change(reply.text)  # "aur 12 ande" before checking out
        reply = _ask([], msg)
    if reply.id == "pickup":
        update: AgentState = {"out": [], "fulfilment": "pickup", "address": None}
        return Command(update=update, goto="name")
    return Command(update={"out": [], "fulfilment": "delivery"}, goto="address")


def address(state: AgentState, runtime: Rt) -> Command[Any]:
    last = runtime.context.last_delivery_address
    msg = address_question(last)
    reply = _ask(state.get("out", []), msg)
    while True:
        if reply.kind == "reply" and reply.id == "same_address" and last:
            return Command(update={"out": [], "address": last}, goto="name")
        text = reply.text.strip() if reply.kind == "text" else ""
        if 1 <= len(text) <= 500:
            return Command(update={"out": [], "address": text}, goto="name")
        reply = _ask([], msg)


def ask_name(state: AgentState, runtime: Rt) -> Command[Any]:
    known = state.get("order_name") or runtime.context.customer_name
    if known:
        return Command(update={"out": [], "order_name": known}, goto="summary")
    prompt = Text("Order kis naam se rakhna hai? Apna naam bhejiye.")
    reply = _ask(state.get("out", []), prompt)
    while True:
        value = " ".join(reply.text.split()) if reply.kind == "text" else ""
        if 1 <= len(value) <= 120 and any(char.isalpha() for char in value):
            return Command(update={"out": [], "order_name": value}, goto="summary")
        reply = _ask([], Text("Apna naam bhejiye (sirf number nahi, 120 letters tak)."))


def summary(state: AgentState, runtime: Rt) -> Command[Any]:
    """Re-price the cart from the live catalogue. Never interrupts, so the key is stable."""
    by_id = {str(p.id): p for p in runtime.context.catalogue}
    kept: list[CartLine] = []
    changed: dict[str, int] = {}
    out = list(state.get("out", []))
    for line in _cart(state):
        product = by_id.get(line.product_id)
        option = (
            next((o for o in product.options if str(o.id) == line.option_id), None)
            if product
            else None
        )
        if product is None or option is None or not product.in_stock:
            out.append(encode(Text(f"{line.name} abhi available nahi hai")))
            continue
        fresh = replace(
            line, price_paise=option.price_paise, priced_base_quantity=option.priced_base_quantity
        )
        if line_total(fresh) != line_total(line):
            changed[str(line.line)] = line_total(line)
        kept.append(fresh)
    cart = [line.to_dict() for line in kept]
    if len(kept) != len(_cart(state)):
        return Command(update={"out": out, "cart": cart}, goto="cart_view")
    update: AgentState = {
        "out": out,
        "cart": cart,
        "changed": changed,
        "place_key": str(uuid.uuid4()),
        "expected_total": sum(line_total(line) for line in kept),
    }
    return Command(update=update, goto="confirm")


async def confirm(state: AgentState, runtime: Rt) -> Command[Any]:
    ctx = runtime.context
    cart = _cart(state)
    msg = order_summary(
        cart,
        state.get("changed", {}),
        state["fulfilment"],
        state.get("address"),
        state.get("order_name") or ctx.customer_name or "",
    )
    reply = _ask(state.get("out", []), msg)
    while reply.id not in ("confirm", "change"):
        if reply.kind == "text" and reply.text.strip():
            return _typed_cart_change(reply.text)  # a change at the summary: nothing placed
        reply = _ask([], msg)
    if reply.id == "change":
        return Command(update={"out": []}, goto="cart_view")
    assert ctx.orders is not None
    order = BotPlaceOrderRequest(
        customer_phone=ctx.phone,
        customer_name=state.get("order_name") or ctx.customer_name,
        fulfilment="delivery" if state["fulfilment"] == "delivery" else "pickup",
        delivery_address=state.get("address"),
        conversation_id=ctx.conversation_id,
        expected_total_paise=state["expected_total"],
        lines=[
            BotPlaceOrderLine(
                product_id=uuid.UUID(line.product_id),
                selling_option_id=uuid.UUID(line.option_id),
                base_quantity=line.base_quantity,
            )
            for line in cart
        ],
    )
    try:
        placed = await ctx.orders.place_order(
            order, uuid.UUID(state["place_key"]), whatsapp_connection_id=ctx.whatsapp_connection_id
        )
    except OrderTotalChanged as err:
        # Back through the node (not a loop here) so the new prices are checkpointed
        # and a resume never replays the call that already answered 409.
        new_cart, changed = _apply_backend_prices(cart, err.lines)
        update: AgentState = {
            "out": [encode(Text("Kuch daam badal gaye hain."))],
            "cart": [line.to_dict() for line in new_cart],
            "changed": changed,
            "expected_total": err.total_paise,
        }
        return Command(update=update, goto="confirm")
    except RetailUnavailable:
        sorry = [encode(Text(_BACKEND_DOWN))]
        return Command(update={"out": sorry}, goto="confirm")
    except RetailRefused:
        # The backend refused the order (product_inactive, invalid_fixed_quantity, ...).
        # Retrying the same cart cannot work: send the customer back to it.
        refused = [encode(Text(_ORDER_REFUSED))]
        return Command(update={"out": refused}, goto="cart_view")
    return Command(update={"out": [], "placed_number": placed.number}, goto="placed")


def _apply_backend_prices(
    cart: list[CartLine], lines: list[dict[str, Any]]
) -> tuple[list[CartLine], dict[str, int]]:
    """Take the prices the backend used; remember each changed line's old total."""
    by_option = {str(entry["selling_option_id"]): entry for entry in lines}
    out: list[CartLine] = []
    changed: dict[str, int] = {}
    for line in cart:
        entry = by_option.get(line.option_id)
        if entry is None:
            out.append(line)
            continue
        fresh = replace(
            line,
            price_paise=int(entry["unit_price_paise"]),
            priced_base_quantity=int(entry["priced_base_quantity"]),
        )
        if line_total(fresh) != line_total(line):
            changed[str(line.line)] = line_total(line)
        out.append(fresh)
    return out, changed


def placed(state: AgentState, runtime: Rt) -> AgentState:
    number = state["placed_number"]
    return {"out": [encode(Text(f"Order #{number} placed. Shop confirm karegi."))]}


def build_graph(checkpointer: Any) -> Any:
    builder = StateGraph(AgentState, context_schema=AgentContext)
    for name, node in (
        ("start", start),
        ("greet", greet),
        ("ask_items", ask_items),
        ("read_items", read_items),
        ("resolve", resolve),
        ("cart_view", show_cart),
        ("fulfilment", fulfilment),
        ("address", address),
        ("name", ask_name),
        ("summary", summary),
        ("confirm", confirm),
        ("placed", placed),
    ):
        builder.add_node(name, node)
    builder.add_edge(START, "start")
    builder.add_edge("placed", END)
    return builder.compile(checkpointer=checkpointer)


def new_thread_id(store_id: uuid.UUID, phone: str) -> str:
    return f"{store_id}:{phone}"
