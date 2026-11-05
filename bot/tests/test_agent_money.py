"""Ordering by money: "20 rupaye ki mirchi" buys what ₹20 buys at the shop's price."""

import uuid
from decimal import Decimal
from typing import Any

from langgraph.checkpoint.memory import InMemorySaver

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.graph import AgentContext
from maneeo_bot.agent.messages import Buttons, Outgoing
from maneeo_bot.agent.parser import ParsedItem, parse_order_text
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming

MIRCHI = ProductView(
    uuid.uuid4(),
    "Hari Mirchi",
    True,
    (OptionView(uuid.uuid4(), "kg", 8000, "measured", 1000, 1000),),
    "gram",
)
MAGGI = ProductView(uuid.uuid4(), "Maggi", True, (OptionView(uuid.uuid4(), "piece", 1500),))

SCRIPT = {
    "hi": [],
    "20 rupaye ki mirchi": [ParsedItem("mirchi", Decimal(20), "rs")],
    "25 ka maggi": [ParsedItem("maggi", Decimal(25), "rs")],
}


class Chat:
    def __init__(self) -> None:
        self.runner = AgentRunner(InMemorySaver())

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return SCRIPT[text]

        self.context = AgentContext("Sharma Store", None, [MIRCHI, MAGGI], understand)

    async def say(self, text: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("text", text), self.context)

    async def tap(self, id: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("reply", id=id), self.context)


def bodies(out: list[Outgoing]) -> str:
    return "\n".join(m.body for m in out if hasattr(m, "body"))


async def test_money_buys_the_weight_of_a_loose_item() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.tap("order")
    out = await chat.say("20 rupaye ki mirchi")
    assert "Hari Mirchi: 250 g = ₹20" in bodies(out)


async def test_money_that_buys_no_whole_packs_asks_how_many() -> None:
    chat = Chat()
    await chat.say("hi")
    await chat.tap("order")
    out = await chat.say("25 ka maggi")  # ₹15 a packet: 1 or 2?
    msg = out[-1]
    assert isinstance(msg, Buttons)
    assert [b.title for b in msg.buttons if b.id != "skip"] == ["1 × piece", "2 × piece"]


def test_the_plain_parser_reads_money_and_pack_words() -> None:
    assert parse_order_text("20 rupaye ki mirchi, 2 pudiya haldi") == [
        ParsedItem("mirchi", Decimal(20), "rs"),
        ParsedItem("haldi", Decimal(2), "pc"),
    ]
