"""Products sold in several sizes: the bot shows the sizes instead of guessing, and one
product can sit in the cart in more than one size."""

import uuid
from decimal import Decimal
from typing import Any

from langgraph.checkpoint.memory import InMemorySaver

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.graph import AgentContext
from maneeo_bot.agent.messages import Buttons, ListMessage, Outgoing
from maneeo_bot.agent.parser import ParsedItem
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming


def _pack(label: str, paise: int, size: int) -> OptionView:
    return OptionView(uuid.uuid4(), label, paise, "fixed", size, size)


SINGLE = _pack("1 cigarette", 1800, 1)
PACK = _pack("Pack of 10", 17000, 10)
GOLD = ProductView(
    uuid.uuid4(),
    "Gold Flake Kings Cigarette",
    True,
    (SINGLE, PACK),
    "piece",
    available_base_quantity=45,
)
HALF = _pack("500 g", 8000, 500)
KILO = _pack("1 kg", 15500, 1000)
DAL = ProductView(uuid.uuid4(), "Toor Dal", True, (HALF, KILO), "gram")
SUGAR = ProductView(
    uuid.uuid4(),
    "Cheeni",
    True,
    (OptionView(uuid.uuid4(), "kg", 4500, "measured", 1000, 1000),),
    "gram",
    available_base_quantity=3000,
)


def _p(
    name: str, qty: float | None = None, unit: str | None = None, action: str = "add"
) -> ParsedItem:
    quantity = None if qty is None else Decimal(str(qty))
    line = 1 if action != "add" else None
    return ParsedItem(name, quantity, unit, action, line)  # type: ignore[arg-type]


SCRIPT = {
    "hi": [],
    "1 gold flake": [_p("gold flake", 1)],
    "2 cigarette": [_p("cigarette", 2)],
    "5 single": [_p("gold flake", 5, "pc")],
    "5 packet gold flake": [_p("gold flake", 5, "pc")],
    "1 kg dal": [_p("toor dal", 1, "kg")],
    "500 g dal": [_p("toor dal", 500, "g")],
    "2 kg cheeni": [_p("cheeni", 2, "kg")],
    "3 kg cheeni": [_p("cheeni", 3, "kg")],
    "cheeni 3 kg kar do": [_p("cheeni", 3, "kg", "set")],
    "1 kg kam": [_p("cheeni", 1, "kg", "decrease")],
}


class Chat:
    def __init__(self) -> None:
        self.runner = AgentRunner(InMemorySaver())

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return SCRIPT[text]

        self.context = AgentContext("Sharma Store", None, [GOLD, DAL, SUGAR], understand)

    async def say(self, text: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("text", text), self.context)

    async def tap(self, id: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("reply", id=id), self.context)

    async def start(self) -> None:
        await self.say("hi")
        await self.tap("order")


def bodies(out: list[Outgoing]) -> str:
    return "\n".join(m.body for m in out if hasattr(m, "body"))


def size_ids(msg: Outgoing) -> list[str]:
    return [row.id for row in msg.rows] if isinstance(msg, ListMessage) else []


async def test_a_count_shows_the_sizes_even_when_the_product_is_in_the_cart() -> None:
    chat = Chat()
    await chat.start()
    out = await chat.say("1 gold flake")
    assert size_ids(out[-1]) == [f"o:{SINGLE.id}", f"o:{PACK.id}"]
    await chat.tap(f"o:{PACK.id}")

    out = await chat.say("2 cigarette")
    assert size_ids(out[-1]) == [f"o:{SINGLE.id}", f"o:{PACK.id}"]  # not 2 packs = 20
    out = await chat.tap(f"o:{SINGLE.id}")
    cart = bodies(out)
    assert "Gold Flake Kings Cigarette: 1 × Pack of 10 = ₹170" in cart
    assert "Gold Flake Kings Cigarette: 2 × 1 cigarette = ₹36" in cart
    assert "Total: ₹206" in cart


async def test_the_same_size_again_asks_to_replace_or_add() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("1 gold flake")
    await chat.tap(f"o:{PACK.id}")
    await chat.say("1 gold flake")
    out = await chat.tap(f"o:{PACK.id}")
    msg = out[-1]
    assert isinstance(msg, Buttons)
    assert [b.id for b in msg.buttons] == ["dup:set", "dup:add", "skip"]
    assert "1 × Pack of 10" in msg.body and "10 pc" not in msg.body
    assert all(len(b.title) <= 20 and not b.title.endswith("…") for b in msg.buttons)
    out = await chat.tap("dup:add")
    assert "Gold Flake Kings Cigarette: 2 × Pack of 10 = ₹340" in bodies(out)


async def test_an_exact_size_picks_that_pack_next_to_another_size() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("1 kg dal")
    out = await chat.say("500 g dal")
    cart = bodies(out)
    assert "Toor Dal: 1 × 1 kg = ₹155" in cart
    assert "Toor Dal: 1 × 500 g = ₹80" in cart


async def test_the_stock_cap_counts_every_line_and_keeps_whole_packs() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("5 single")
    await chat.tap(f"o:{SINGLE.id}")
    await chat.say("5 packet gold flake")
    out = await chat.tap(f"o:{PACK.id}")  # 5 + 50 > 45: only 4 packs fit next to 5 singles
    msg = out[-1]
    assert isinstance(msg, Buttons) and "cap_ok" in [b.id for b in msg.buttons]
    assert "4 × Pack of 10" in msg.body
    out = await chat.tap("cap_ok")
    cart = bodies(out)
    assert "Gold Flake Kings Cigarette: 5 × 1 cigarette" in cart
    assert "Gold Flake Kings Cigarette: 4 × Pack of 10" in cart


async def test_setting_a_line_does_not_count_its_old_amount() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("2 kg cheeni")
    out = await chat.say("cheeni 3 kg kar do")  # 3 kg is all the stock, but allowed
    assert "available" not in bodies(out)
    assert "Cheeni: 3 kg" in bodies(out)


async def test_taking_some_away_never_hits_the_stock_cap() -> None:
    chat = Chat()
    await chat.start()
    await chat.say("3 kg cheeni")
    out = await chat.say("1 kg kam")
    assert "available" not in bodies(out)
    assert "Cheeni: 2 kg" in bodies(out)
