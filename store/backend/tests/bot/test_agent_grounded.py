"""Items that carry catalogue ids (a catalogue-grounded parse): the bot uses the product
and size the model picked. An item the model checked with no product is not sold, or is
one of the model's matches; only unchecked items (the test parser) are matched by name."""

import uuid
from decimal import Decimal
from typing import Any

from langgraph.checkpoint.memory import InMemorySaver

from src.bot.agent.catalog_view import OptionView, ProductView
from src.bot.agent.graph import AgentContext
from src.bot.agent.messages import ListMessage, Outgoing
from src.bot.agent.parser import ParsedItem
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming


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


# --- the model checked the item against the catalogue: its answer is final -------------

KETCHUP = _piece("Fresh Tomato Ketchup 90 g", 3000)
WITH_KETCHUP = [*CATALOGUE, KETCHUP]
CHECKED: dict[str, list[ParsedItem]] = {
    "hi": [],
    "1 kg aloo": [item("potato", 1, "kg", checked=True)],
    "2 biscuit": [
        item("biscuit", 2, matches=(str(PARLE.id), str(OREO.id)), checked=True),
    ],
    "1 marie": [item("marie", 1, matches=(str(MARIE.id),), checked=True)],
}


class CheckedChat(Chat):
    def __init__(self) -> None:
        super().__init__()

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return CHECKED[text]

        self.context = AgentContext("Sharma Store", None, WITH_KETCHUP, understand)


async def test_an_item_the_shop_does_not_sell_is_never_matched_by_spelling() -> None:
    chat = CheckedChat()
    await chat.start()
    out = await chat.say("1 kg aloo")
    text = bodies(out)
    assert "“potato” is dukaan mein nahi mila." in text
    assert "Ketchup" not in text
    assert not any(isinstance(m, ListMessage) for m in out)


async def test_a_first_message_the_shop_cannot_fill_is_answered_not_the_menu() -> None:
    out = await CheckedChat().say("1 kg aloo")
    assert "“potato” is dukaan mein nahi mila." in bodies(out)


async def test_the_which_one_list_shows_only_the_models_matches() -> None:
    chat = CheckedChat()
    await chat.start()
    out = await chat.say("2 biscuit")
    assert isinstance(out[-1], ListMessage)
    # the model's two, not what the name "biscuit" finds (Parle-G and Marie Gold)
    assert [r.title for r in out[-1].rows] == ["Parle-G Biscuits", "Original Oreo", "None of these"]


async def test_a_single_match_is_used_directly() -> None:
    chat = CheckedChat()
    await chat.start()
    out = await chat.say("1 marie")
    assert "Marie Gold Biscuits: 1 × piece = ₹10" in bodies(out)


# --- the model's product does not suit the amount: ask before adding it ----------------

from src.bot.agent.amounts import Amount, doubtful_pick  # noqa: E402
from src.bot.agent.messages import Buttons  # noqa: E402

SEV_PACK = OptionView(uuid.uuid4(), "22 g", 1000, "fixed", 22, 22)
ALOO_SEV = ProductView(uuid.uuid4(), "Aloo Sev 22 g", True, (SEV_PACK,), "gram")
LOOSE = OptionView(uuid.uuid4(), "per kg", 4000, "measured", 1, 1000)
LOOSE_RICE = ProductView(uuid.uuid4(), "Chawal (Rice)", True, (LOOSE,), "gram")


def test_a_weight_far_beyond_the_biggest_pack_is_doubtful() -> None:
    kilo = Amount(Decimal(1), "kg")
    assert doubtful_pick(ALOO_SEV, kilo)  # 1 kg of a 22 g snack pack
    assert doubtful_pick(PARLE, kilo)  # a weight for something sold by count
    ketchup = ProductView(
        uuid.uuid4(), "Fresh Tomato Ketchup 90 g", True,
        (OptionView(uuid.uuid4(), "90 g", 1500, "fixed", 90, 90),), "gram",
    )  # fmt: skip
    assert doubtful_pick(ketchup, Amount(Decimal(500), "g"))  # "500 g tamatar": 6 packs
    assert not doubtful_pick(ketchup, Amount(Decimal(180), "g"))  # two packs
    assert not doubtful_pick(DAL, Amount(Decimal(2), "kg"))  # 2 x 1 kg packs
    assert not doubtful_pick(DAL, Amount(Decimal(5), "kg"))  # still a sensible order
    assert not doubtful_pick(LOOSE_RICE, Amount(Decimal(25), "kg"))  # sold loose
    assert not doubtful_pick(ALOO_SEV, Amount(Decimal(4), None))  # a count of packs
    assert not doubtful_pick(ALOO_SEV, Amount(Decimal(20), "rs"))  # money


SEV_SCRIPT: dict[str, list[ParsedItem]] = {
    "hi": [],
    "1 kg aloo": [item("potato", 1, "kg", product_id=str(ALOO_SEV.id), checked=True)],
    "2 aloo sev": [item("aloo sev", 2, product_id=str(ALOO_SEV.id), checked=True)],
}


class SevChat(Chat):
    def __init__(self) -> None:
        super().__init__()

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return SEV_SCRIPT[text]

        self.context = AgentContext("Sharma Store", None, [*CATALOGUE, ALOO_SEV], understand)


async def test_a_doubtful_pick_is_asked_and_no_means_not_sold() -> None:
    chat = SevChat()
    await chat.start()
    out = await chat.say("1 kg aloo")
    assert isinstance(out[-1], Buttons)
    assert "“potato” ke liye humare paas Aloo Sev 22 g (22 g) hai. Yahi chahiye?" in out[-1].body
    out = await chat.tap("pick:no")
    assert "“potato” is dukaan mein nahi mila." in bodies(out)
    assert "Aloo Sev" not in bodies(out)


async def test_a_doubtful_pick_confirmed_goes_on_to_the_amount() -> None:
    chat = SevChat()
    await chat.start()
    await chat.say("1 kg aloo")
    out = await chat.tap("pick:yes")
    assert "Aloo Sev 22 g" in bodies(out)  # on to fitting 1 kg to its packs
    assert "Yahi chahiye" not in bodies(out)


async def test_a_count_of_the_right_product_is_not_questioned() -> None:
    chat = SevChat()
    await chat.start()
    out = await chat.say("2 aloo sev")
    assert "Yahi chahiye" not in bodies(out)
    assert "Aloo Sev 22 g: 2 × 22 g" in bodies(out)
