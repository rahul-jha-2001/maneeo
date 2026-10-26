import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from decimal import Decimal
from typing import Any, TypedDict

from langgraph.graph import END, START, StateGraph
from langgraph.runtime import Runtime
from langgraph.types import Command, interrupt

from src.agent.catalog_view import OptionView, ProductView
from src.agent.matcher import match_product
from src.agent.messages import Outgoing, Text, encode
from src.agent.parser import ParsedItem, parse_order_text
from src.agent.presenters import basket_review, greeting, option_list, product_list
from src.agent.types import Incoming

_DEFAULT_PROMPT = "What would you like to order? Send items one by one or all at once."


async def _plain_understand(text: str) -> list[ParsedItem]:
    return parse_order_text(text)


@dataclass(frozen=True)
class AgentContext:
    """Per-call inputs. Passed as runtime context so they never enter the checkpoint."""

    store_name: str
    customer_name: str | None  # None means a first-time customer
    catalogue: list[ProductView]
    understand: Callable[[str], Awaitable[list[ParsedItem]]] = field(default=_plain_understand)


class AgentState(TypedDict, total=False):
    basket: list[dict[str, Any]]  # JSON-only so any checkpointer can store it
    queue: list[dict[str, Any]]
    out: list[dict[str, Any]]  # replies to send before the next question
    prompt: str


Rt = Runtime[AgentContext]


def _ask(pre: list[dict[str, Any]], *msgs: Outgoing) -> Incoming:
    """Send replies and wait for the customer's next message."""
    raw = interrupt([*pre, *(encode(m) for m in msgs)])
    return Incoming(kind=raw["kind"], text=raw.get("text", ""), id=raw.get("id", ""))


def _choose[T](pre: list[dict[str, Any]], msg: Outgoing, valid: dict[str, T]) -> T | None:
    """Ask until the customer taps a valid row; ``None`` means "none of these"."""
    reply = _ask(pre, msg)
    while reply.id != "none" and reply.id not in valid:
        reply = _ask([], Text("Please pick one of the options in the list."), msg)
    return valid.get(reply.id)


def _item(item: ParsedItem) -> dict[str, Any]:
    return {"text": item.text, "quantity": str(item.quantity) if item.quantity else None}


def _quantity(raw: str | None) -> int:
    qty = Decimal(raw) if raw else Decimal(1)
    return int(qty) if qty >= 1 and qty == int(qty) else 1


def greet(state: AgentState, runtime: Rt) -> Command[Any]:
    ctx = runtime.context
    reply = _ask(state.get("out", []), greeting(ctx.store_name, ctx.customer_name))
    if reply.id == "order":
        return Command(update={"out": [], "prompt": _DEFAULT_PROMPT}, goto="ask_items")
    soon = [encode(Text("That's coming soon. For now you can place a new order."))]
    if reply.id in ("past_orders", "track_order"):
        return Command(update={"out": soon}, goto="greet")
    return Command(update={"out": []}, goto="greet")


async def ask_items(state: AgentState, runtime: Rt) -> Command[Any]:
    reply = _ask(state.get("out", []), Text(state.get("prompt", _DEFAULT_PROMPT)))
    while True:
        items = await runtime.context.understand(reply.text) if reply.kind == "text" else []
        if items:
            break
        reply = _ask(
            [], Text("Please tell me what you'd like, for example “2 kg rice, 1 litre oil”.")
        )
    return Command(update={"out": [], "queue": [_item(i) for i in items]}, goto="resolve")


def resolve(state: AgentState, runtime: Rt) -> Command[Any]:
    """Work through queued items, asking one question at a time when unsure."""
    catalogue = runtime.context.catalogue
    basket = list(state.get("basket", []))
    out = list(state.get("out", []))
    for item in state.get("queue", []):
        result = match_product(item["text"], catalogue)
        available = [p for p in result.candidates if p.in_stock]
        if result.kind == "none":
            out.append(encode(Text(f"Sorry, I couldn't find “{item['text']}” in this store.")))
            continue
        if not available:
            out.append(encode(Text(f"Sorry, {result.candidates[0].name} is out of stock.")))
            continue
        if result.kind == "direct":
            product: ProductView | None = available[0]
        else:
            product = _choose(
                out, product_list(item["text"], available), {f"p:{p.id}": p for p in available}
            )
            out = []
        if product is None:
            continue
        option: OptionView | None = product.options[0]
        if len(product.options) > 1:
            option = _choose(out, option_list(product), {f"o:{o.id}": o for o in product.options})
            out = []
        if option is None:
            continue
        basket.append(
            {
                "product_id": str(product.id),
                "option_id": str(option.id),
                "name": product.name,
                "option_label": option.label,
                "unit_price_paise": option.price_paise,  # locked when added
                "quantity": _quantity(item["quantity"]),
            }
        )
    if not basket:
        update: AgentState = {
            "out": out,
            "queue": [],
            "prompt": "Your basket is empty. What would you like to order?",
        }
        return Command(update=update, goto="ask_items")
    return Command(update={"out": out, "queue": [], "basket": basket}, goto="review")


def review(state: AgentState, runtime: Rt) -> Command[Any]:
    msg = basket_review(state["basket"])
    reply = _ask(state.get("out", []), msg)
    while reply.id not in ("confirm", "add_more"):
        reply = _ask([], msg)
    if reply.id == "add_more":
        return Command(
            update={"out": [], "prompt": "Sure, what else would you like?"}, goto="ask_items"
        )
    return Command(update={"out": []}, goto="fulfilment")


def fulfilment(state: AgentState, runtime: Rt) -> AgentState:
    return {"out": [encode(Text("Great! Next I'll ask for pickup or delivery (coming soon)."))]}


def build_graph(checkpointer: Any) -> Any:
    builder = StateGraph(AgentState, context_schema=AgentContext)
    for name, node in (
        ("greet", greet),
        ("ask_items", ask_items),
        ("resolve", resolve),
        ("review", review),
        ("fulfilment", fulfilment),
    ):
        builder.add_node(name, node)
    builder.add_edge(START, "greet")
    builder.add_edge("fulfilment", END)
    return builder.compile(checkpointer=checkpointer)


def new_thread_id(store_id: uuid.UUID, phone: str) -> str:
    return f"{store_id}:{phone}"
