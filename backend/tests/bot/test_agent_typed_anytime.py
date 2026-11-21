"""A customer can type at any step that offers buttons: the text is read as an order
message instead of being ignored and the same question asked again."""

import uuid
from decimal import Decimal
from typing import Any

from langgraph.checkpoint.memory import InMemorySaver

from src.bot.agent.catalog_view import OptionView, ProductView
from src.bot.agent.graph import AgentContext
from src.bot.agent.messages import Buttons, Outgoing
from src.bot.agent.parser import ParsedItem
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming
from tests.bot.fake_retail import FakeRetail


def _piece(name: str, paise: int) -> ProductView:
    return ProductView(uuid.uuid4(), name, True, (OptionView(uuid.uuid4(), "piece", paise),))


PARLE = _piece("Parle-G Biscuits", 500)
MAGGI = _piece("Maggi Noodles", 1500)

SCRIPT: dict[str, list[ParsedItem]] = {
    "hi": [],
    "kaise ho": [],
    "mujhe 2 parle g chahiye": [ParsedItem("parle-g biscuits", Decimal(2), None)],
    "aur 2 maggi": [ParsedItem("maggi noodles", Decimal(2), None)],
    "aur 12 ande": [ParsedItem("eggs", Decimal(12), "pc")],
    "ande hai?": [ParsedItem("eggs", None, None, "ask")],
    # the model sometimes reads "aur" as "more of the last line" for a new product
    "aur 12 ande (as increase)": [ParsedItem("eggs", Decimal(12), "pc", "increase", 1)],
    "aur 2 maggi (as increase)": [ParsedItem("maggi noodles", Decimal(2), None, "increase", 1)],
}


class Chat:
    def __init__(self) -> None:
        self.runner = AgentRunner(InMemorySaver())
        self.api = FakeRetail(uuid.uuid4())

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return SCRIPT[text]

        self.context = AgentContext(
            "Sharma Store",
            "Asha",
            [PARLE, MAGGI],
            understand,
            phone="+919800000001",
            orders=self.api,
        )

    async def say(self, text: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("text", text), self.context)

    async def tap(self, id: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("reply", id=id), self.context)


def bodies(out: list[Outgoing]) -> str:
    return "\n".join(m.body for m in out if hasattr(m, "body"))


def buttons(msg: Outgoing) -> list[str]:
    return [b.id for b in msg.buttons] if isinstance(msg, Buttons) else []


async def test_an_order_typed_at_the_greeting_starts_the_order() -> None:
    chat = Chat()
    await chat.say("hi")
    out = await chat.say("mujhe 2 parle g chahiye")
    assert "Parle-G Biscuits: 2 × piece = ₹10" in bodies(out)
    assert "place_order" in buttons(out[-1])


async def test_small_talk_at_the_greeting_gets_the_greeting_again() -> None:
    chat = Chat()
    await chat.say("hi")
    out = await chat.say("kaise ho")
    assert buttons(out[-1]) == ["order", "past_orders", "track_order"]


async def test_an_item_typed_at_pickup_or_delivery_goes_into_the_cart() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.say("mujhe 2 parle g chahiye")
    out = await chat.tap("place_order")
    assert buttons(out[-1]) == ["pickup", "delivery"]
    out = await chat.say("aur 2 maggi")
    cart = bodies(out)
    assert "Parle-G Biscuits: 2 × piece" in cart and "Maggi Noodles: 2 × piece" in cart
    assert "place_order" in buttons(out[-1])
    out = await chat.tap("place_order")
    assert buttons(out[-1]) == ["pickup", "delivery"]  # and on to the order with both


async def test_an_unknown_item_typed_at_pickup_or_delivery_is_answered() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.say("mujhe 2 parle g chahiye")
    await chat.tap("place_order")
    out = await chat.say("aur 12 ande")
    assert "eggs" in bodies(out).lower()  # told it was not found, never the same question
    assert buttons(out[-1]) != ["pickup", "delivery"]


async def test_an_item_typed_at_the_summary_goes_into_the_cart() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.say("mujhe 2 parle g chahiye")
    await chat.tap("place_order")
    out = await chat.tap("pickup")
    assert buttons(out[-1]) == ["confirm", "change"]
    out = await chat.say("aur 2 maggi")
    assert "Maggi Noodles: 2 × piece" in bodies(out)
    assert not chat.api.calls  # nothing was placed


async def test_more_of_a_product_not_in_the_cart_is_an_add() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.say("mujhe 2 parle g chahiye")
    out = await chat.say("aur 2 maggi (as increase)")
    cart = bodies(out)
    assert "Parle-G Biscuits: 2 × piece" in cart  # line 1 is untouched
    assert "Maggi Noodles: 2 × piece" in cart
    assert "kaunsi line" not in cart


async def test_more_of_an_unknown_product_says_it_was_not_found() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.say("mujhe 2 parle g chahiye")
    await chat.tap("place_order")
    out = await chat.say("aur 12 ande (as increase)")
    assert "eggs" in bodies(out).lower()
    assert "kaunsi line" not in bodies(out)


async def test_a_question_at_the_greeting_is_answered_even_for_a_product_not_sold() -> None:
    chat = Chat()
    await chat.say("hi")
    out = await chat.say("ande hai?")
    assert "nahi mila" in bodies(out)
