"""Items that carry catalogue ids (a catalogue-grounded parse): the bot uses the product
and size the model picked, and falls back to name matching when an id is unknown."""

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
MARIE = _piece("Marie Gold Biscuits", 1000)
OREO = _piece("Original Oreo", 1000)  # a biscuit without "biscuit" in its name
ATTA = _piece("Atta", 4000, in_stock=False)
HALF = OptionView(uuid.uuid4(), "500 g", 8000, "fixed", 500, 500)
KILO = OptionView(uuid.uuid4(), "1 kg", 15500, "fixed", 1000, 1000)
DAL = ProductView(uuid.uuid4(), "Toor Dal", True, (HALF, KILO), "gram")
CATALOGUE = [PARLE, MARIE, OREO, ATTA, DAL]


def item(text: str, qty: int | None = None, unit: str | None = None, **ids: Any) -> ParsedItem:
    return ParsedItem(text, None if qty is None else Decimal(qty), unit, **ids)


SCRIPT: dict[str, list[ParsedItem]] = {
    "hi": [],
    # by name "biscuit" is ambiguous; the model knew it was Parle-G
    "2 biscuit wala parle": [item("biscuit", 2, product_id=str(PARLE.id))],
    "1 kilo wali dal": [item("dal", 1, product_id=str(DAL.id), option_id=str(KILO.id))],
    "2 parle (unknown id)": [item("parle-g biscuits", 2, product_id=str(uuid.uuid4()))],
    "atta 2": [item("atta", 2, product_id=str(ATTA.id))],
    "biscuit me kya hai": [
        ParsedItem("biscuit", None, None, "ask", matches=(str(OREO.id), str(PARLE.id)))
    ],
    "woh dal 1 aur": [
        ParsedItem("woh wala", Decimal(1), None, "increase", 2, product_id=str(DAL.id))
    ],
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


async def test_a_product_id_skips_the_which_one_list() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("2 biscuit wala parle")
    assert "Parle-G Biscuits: 2 × piece = ₹10" in bodies(out)


async def test_a_named_size_skips_the_size_question() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("1 kilo wali dal")
    assert "Toor Dal: 1 × 1 kg = ₹155" in bodies(out)


async def test_an_unknown_id_falls_back_to_the_name() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("2 parle (unknown id)")
    assert "Parle-G Biscuits: 2 × piece = ₹10" in bodies(out)


async def test_a_product_id_that_is_out_of_stock_says_so() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("atta 2")
    assert "Atta abhi stock mein nahi hai." in bodies(out)


async def test_a_question_lists_name_matches_then_the_models_other_matches() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("biscuit me kya hai")
    msg = out[-1]
    assert isinstance(msg, ListMessage)
    ids = [row.id for row in msg.rows]
    # products named "biscuit" first; then the model's other matches (Oreo has no
    # "biscuit" in its name, and the model sometimes adds a snack that is not one)
    assert ids == [f"p:{PARLE.id}", f"p:{MARIE.id}", f"p:{OREO.id}", "none"]


async def test_a_change_by_product_id_finds_its_line() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("2 biscuit wala parle")
    await chat.say("1 kilo wali dal")
    out = await chat.say("woh dal 1 aur")
    assert "Toor Dal: 2 × 1 kg = ₹310" in bodies(out)
