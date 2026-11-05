"""Questions about what the shop has: "biscuit me kya kya hai" lists the biscuits, and a
tap on one adds it. A question never changes the cart by itself."""

import uuid
from decimal import Decimal
from typing import Any

from langgraph.checkpoint.memory import InMemorySaver

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.graph import AgentContext
from maneeo_bot.agent.messages import ListMessage, Outgoing
from maneeo_bot.agent.parser import ParsedItem
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming


def _piece(name: str, paise: int, in_stock: bool = True) -> ProductView:
    return ProductView(uuid.uuid4(), name, in_stock, (OptionView(uuid.uuid4(), "piece", paise),))


PARLE = _piece("Parle-G Biscuits", 500)
BOURBON = _piece("Bourbon Biscuits", 1000)
MARIE = _piece("Marie Gold Biscuits", 1000, in_stock=False)
MAGGI = _piece("Maggi Noodles", 1500)
ATTA = ProductView(
    uuid.uuid4(),
    "Atta",
    False,
    (OptionView(uuid.uuid4(), "kg", 4000, "measured", 1000, 1000),),
    "gram",
)
SEV = _piece("Aloo Sev 22 g", 1000)  # a number in a name must not swallow "2"
CATALOGUE = [PARLE, BOURBON, MARIE, MAGGI, ATTA, SEV]


def ask(name: str) -> ParsedItem:
    return ParsedItem(name, None, None, "ask")


SCRIPT: dict[str, list[ParsedItem]] = {
    "hi": [],
    "biscuit me kya kya hai": [ask("biscuit")],
    "2 maggi aur biscuit me kya hai": [ParsedItem("maggi", Decimal(2), None), ask("biscuit")],
    "atta hai kya": [ask("atta")],
    "paneer hai kya": [ask("paneer")],
    "kya kya milta hai": [],
    "2": [ParsedItem("2", Decimal(2), None)],
    "3 bourbon biscuits": [ParsedItem("bourbon biscuits", Decimal(3), None)],
}


class Chat:
    def __init__(self) -> None:
        self.runner = AgentRunner(InMemorySaver())

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return SCRIPT[text]

        self.context = AgentContext("Sharma Store", None, CATALOGUE, understand)

    async def say(self, text: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("text", text), self.context)

    async def tap(self, id: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("reply", id=id), self.context)

    async def start(self) -> None:
        await self.say("hi")
        await self.tap("order")


def bodies(out: list[Outgoing]) -> str:
    return "\n".join(m.body for m in out if hasattr(m, "body"))


def rows(msg: Outgoing) -> list[str]:
    return [row.id for row in msg.rows] if isinstance(msg, ListMessage) else []


async def test_a_question_lists_the_matching_products_in_stock() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("biscuit me kya kya hai")
    msg = out[-1]
    assert isinstance(msg, ListMessage)
    assert rows(msg) == [f"p:{PARLE.id}", f"p:{BOURBON.id}", "none"]  # Marie is out of stock
    assert "biscuit" in msg.body.lower()
    assert [row.description for row in msg.rows[:2]] == ["₹5", "₹10"]


async def test_tapping_a_listed_product_adds_it() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("biscuit me kya kya hai")
    out = await chat.tap(f"p:{BOURBON.id}")
    assert "Kitne" in bodies(out)  # how many?
    out = await chat.say("2")
    assert "Bourbon Biscuits: 2 × piece = ₹20" in bodies(out)


async def test_nothing_from_the_list_leaves_the_cart_as_it_was() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("2 maggi aur biscuit me kya hai")
    out = await chat.tap("none")
    cart = bodies(out)
    assert "Maggi Noodles: 2 × piece = ₹30" in cart
    assert "Biscuits:" not in cart


async def test_typing_instead_of_tapping_is_a_new_message_and_the_list_is_not_repeated() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("biscuit me kya kya hai")
    out = await chat.say("3 bourbon biscuits")
    assert "mein ye hain" not in bodies(out)  # the question is not asked again
    assert "Bourbon Biscuits: 3 × piece = ₹30" in bodies(out)


async def test_a_question_about_an_out_of_stock_product_says_so() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("atta hai kya")
    assert "Atta abhi stock mein nahi hai." in bodies(out)


async def test_a_question_about_a_product_the_shop_does_not_sell_says_so() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("paneer hai kya")
    assert "paneer" in bodies(out) and "nahi mila" in bodies(out)


async def test_a_question_without_a_product_asks_what_they_are_looking_for() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("kya kya milta hai")
    assert "Kya dhoondh rahe hain" in bodies(out)


async def test_a_bare_number_answers_how_many_even_when_names_have_numbers() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("2 maggi aur biscuit me kya hai")
    await chat.tap(f"p:{BOURBON.id}")
    out = await chat.say("2")
    cart = bodies(out)
    assert "Bourbon Biscuits: 2 × piece = ₹20" in cart
    assert "Maggi Noodles: 2 × piece = ₹30" in cart  # never "2 more maggi"
    assert "mein ye hain" not in cart
