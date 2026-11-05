import uuid

import pytest
from langgraph.checkpoint.memory import InMemorySaver

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.graph import AgentContext
from maneeo_bot.agent.messages import Buttons, ListMessage, Outgoing, Text
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming


def _pack(label: str, paise: int, size: int) -> OptionView:
    return OptionView(uuid.uuid4(), label, paise, "fixed", size, size)


SALT = ProductView(uuid.uuid4(), "Tata Salt", True, (_pack("1 kg", 2800, 1000),), "gram")
RICE_A = ProductView(
    uuid.uuid4(),
    "Basmati Rice",
    True,
    (_pack("1 kg", 9000, 1000), _pack("5 kg", 42000, 5000)),
    "gram",
)
RICE_B = ProductView(uuid.uuid4(), "Sona Masoori Rice", True, (_pack("1 kg", 6000, 1000),), "gram")
SUGAR = ProductView(
    uuid.uuid4(),
    "Sugar",
    True,
    (OptionView(uuid.uuid4(), "per kg", 4500, "measured", 1000, 1000),),
    "gram",
)
OOS = ProductView(uuid.uuid4(), "Fresh Milk", False, (_pack("1 l", 6000, 1000),), "millilitre")
CATALOGUE = [SALT, RICE_A, RICE_B, SUGAR, OOS]
OPENING = "Aap kya order karna chahenge"


class Chat:
    def __init__(self, customer_name: str | None = None) -> None:
        self.runner = AgentRunner(InMemorySaver())
        self.context = AgentContext("Sharma Store", customer_name, CATALOGUE)

    async def say(self, text: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("text", text), self.context)

    async def tap(self, id: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("reply", id=id), self.context)

    async def start_order(self) -> None:
        await self.say("hi")
        await self.tap("order")


def bodies(out: list[Outgoing]) -> str:
    return "\n".join(m.body for m in out if hasattr(m, "body"))


def button_ids(msg: Outgoing) -> list[str]:
    return [b.id for b in msg.buttons] if isinstance(msg, Buttons) else []


# --- opening -------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_new_customer_sees_the_opening_with_order_button() -> None:
    out = await Chat().say("hi")
    msg = out[0]
    assert isinstance(msg, Buttons)
    assert button_ids(msg) == ["order"]
    assert "Sharma Store" in msg.body and OPENING in msg.body


@pytest.mark.asyncio
async def test_returning_customer_gets_name_and_three_buttons() -> None:
    out = await Chat("Asha").say("hello")
    msg = out[0]
    assert isinstance(msg, Buttons)
    assert "Asha" in msg.body and OPENING in msg.body
    assert button_ids(msg) == ["order", "past_orders", "track_order"]


@pytest.mark.asyncio
async def test_past_orders_is_a_stub_and_returns_to_menu() -> None:
    chat = Chat("Asha")
    await chat.say("hi")
    out = await chat.tap("past_orders")
    assert "coming soon" in bodies(out)
    assert isinstance(out[-1], Buttons)


@pytest.mark.asyncio
async def test_order_button_asks_what_to_order() -> None:
    chat = Chat()
    await chat.say("hi")
    out = await chat.tap("order")
    assert isinstance(out[0], Text)
    assert "order" in out[0].body.lower()


# --- adding with amounts -------------------------------------------------------------


@pytest.mark.asyncio
async def test_count_of_a_single_pack_goes_straight_into_the_cart() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 tata salt")
    assert "Tata Salt: 2 × 1 kg" in bodies(out)
    assert "₹56" in bodies(out)
    assert "place_order" in button_ids(out[-1])


@pytest.mark.asyncio
async def test_whole_packs_are_added_without_questions() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 kg basmati rice")
    assert "Basmati Rice: 2 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_item_without_amount_asks_how_much_then_adds() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("sugar")
    assert "Kitna" in bodies(out)
    out = await chat.say("aadha kilo")
    assert "Sugar: 500 g" in bodies(out)
    assert "place_order" in button_ids(out[-1])


@pytest.mark.asyncio
async def test_amount_question_can_be_skipped() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("sugar")
    out = await chat.tap("skip")
    assert "cart khali" in bodies(out).lower()


@pytest.mark.asyncio
async def test_unreadable_amount_is_asked_again() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("sugar")
    out = await chat.say("pata nahi")
    assert "Kitna" in bodies(out)


@pytest.mark.asyncio
async def test_amount_that_does_not_fit_asks_with_buttons() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("700 g basmati rice")
    msg = out[-1]
    assert isinstance(msg, Buttons)
    fit = next(i for i in button_ids(msg) if i.startswith("fit:"))
    out = await chat.tap(fit)
    assert "Basmati Rice: 1 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_unit_that_does_not_fit_the_product_asks_the_amount_again() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 litre basmati rice")
    assert "Kitna" in bodies(out)
    out = await chat.say("1 kg")
    assert "Basmati Rice: 1 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_ambiguous_item_asks_which_product_then_how_much() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("rice")
    listing = out[-1]
    assert isinstance(listing, ListMessage)
    titles = {r.title for r in listing.rows}
    assert {"Basmati Rice", "Sona Masoori Rice", "None of these"} <= titles
    assert any("₹90" in (r.description or "") for r in listing.rows)

    basmati = next(r for r in listing.rows if r.title == "Basmati Rice")
    out = await chat.tap(basmati.id)
    assert "Kitna" in bodies(out)
    out = await chat.say("5 kg")
    assert "Basmati Rice: 1 × 5 kg" in bodies(out)
    assert "₹420" in bodies(out)


@pytest.mark.asyncio
async def test_count_with_several_sizes_asks_the_size() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 basmati rice")
    options = out[-1]
    assert isinstance(options, ListMessage)
    out = await chat.tap(next(r.id for r in options.rows if r.title == "5 kg"))
    assert "Basmati Rice: 2 × 5 kg" in bodies(out)


@pytest.mark.asyncio
async def test_multi_item_message_resolves_one_question_at_a_time() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 tata salt, rice")
    assert isinstance(out[-1], ListMessage)  # asking about rice
    rice = next(r for r in out[-1].rows if r.title == "Sona Masoori Rice")
    await chat.tap(rice.id)
    out = await chat.say("1 kg")
    cart = bodies(out)
    assert "Tata Salt: 2 × 1 kg" in cart and "Sona Masoori Rice: 1 × 1 kg" in cart


@pytest.mark.asyncio
async def test_unknown_item_is_reported_not_dropped_silently() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("laptop")
    assert "laptop" in bodies(out)


@pytest.mark.asyncio
async def test_out_of_stock_item_is_not_added() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 fresh milk")
    assert "out of stock" in bodies(out).lower()
    assert "Fresh Milk:" not in bodies(out)


@pytest.mark.asyncio
async def test_none_of_these_skips_the_item() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("rice")
    out = await chat.tap("none")
    assert "cart khali" in bodies(out).lower()


@pytest.mark.asyncio
async def test_invalid_pick_re_asks_the_same_question() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("rice")
    out = await chat.tap("p:not-a-product")
    assert "pick one" in bodies(out).lower()
    assert isinstance(out[-1], ListMessage)


# --- the cart view and placing the order ---------------------------------------------


@pytest.mark.asyncio
async def test_place_order_goes_to_fulfilment_and_next_message_restarts() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("2 tata salt")
    out = await chat.tap("place_order")
    assert "pickup or delivery" in bodies(out)
    out = await chat.say("hi again")
    assert isinstance(out[0], Buttons)  # fresh conversation, empty cart
    await chat.tap("order")
    out = await chat.say("1 tata salt")
    assert "Total: ₹28" in bodies(out)


@pytest.mark.asyncio
async def test_add_more_keeps_the_cart() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("2 tata salt")
    await chat.tap("add_more")
    out = await chat.say("2 kg basmati rice")
    cart = bodies(out)
    assert "Tata Salt" in cart and "Basmati Rice" in cart


@pytest.mark.asyncio
async def test_typing_at_the_cart_view_adds_more() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("2 tata salt")
    out = await chat.say("1 kg basmati rice")
    cart = bodies(out)
    assert "Tata Salt" in cart and "Basmati Rice" in cart


# --- first message already contains the order ----------------------------------------


@pytest.mark.asyncio
async def test_first_message_with_a_list_skips_the_order_button() -> None:
    out = await Chat().say("2 tata salt")
    assert OPENING not in bodies(out)
    assert "Tata Salt: 2 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_returning_customer_with_a_list_is_greeted_by_name_without_the_menu() -> None:
    out = await Chat("Asha").say("2 tata salt")
    assert "Asha" in bodies(out)
    assert "Tata Salt: 2 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_plain_greeting_still_shows_the_opening() -> None:
    out = await Chat().say("hello there")
    assert isinstance(out[0], Buttons) and OPENING in out[0].body


@pytest.mark.asyncio
async def test_first_message_with_unknown_words_only_shows_the_opening() -> None:
    out = await Chat().say("laptop")
    assert isinstance(out[-1], Buttons) and OPENING in out[-1].body


# --- unclear and unknown items -------------------------------------------------------


@pytest.mark.asyncio
async def test_ambiguous_item_invites_retyping() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("rice")
    assert isinstance(out[-1], ListMessage)
    assert "type" in out[-1].body.lower()


@pytest.mark.asyncio
async def test_retyped_name_resolves_an_ambiguous_item() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("rice")
    out = await chat.say("basmati")
    assert "Kitna Basmati Rice" in bodies(out)


@pytest.mark.asyncio
async def test_unknown_item_offers_close_suggestions() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("basmatee chawal")
    listing = out[-1]
    assert isinstance(listing, ListMessage)
    assert "Basmati Rice" in {r.title for r in listing.rows}
    assert "Skip this item" in {r.title for r in listing.rows}


@pytest.mark.asyncio
async def test_unknown_item_without_suggestions_can_be_retyped() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("laptop")
    assert "laptop" in bodies(out)
    assert isinstance(out[-1], Buttons) and "skip" in out[-1].buttons[0].id
    out = await chat.say("tata salt")
    assert "Kitne" in bodies(out) or "Kitna" in bodies(out)
    out = await chat.say("1")
    assert "Tata Salt: 1 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_skip_button_drops_an_unknown_item() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("laptop, 1 tata salt")
    out = await chat.tap("skip")
    cart = bodies(out)
    assert "Tata Salt: 1 × 1 kg" in cart and "laptop" not in cart.split("Aapka cart")[-1]


@pytest.mark.asyncio
async def test_retyping_gives_up_after_two_tries() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("laptop")
    await chat.say("xyzzy")
    out = await chat.say("qwerty")
    assert "skipping" in bodies(out).lower()


# --- cart changes (parser stubbed: these test the graph, not the model) ------------------

from decimal import Decimal  # noqa: E402
from typing import Any  # noqa: E402

from maneeo_bot.agent.parser import ParsedItem  # noqa: E402


def _p(
    name: str,
    qty: float | None = None,
    unit: str | None = None,
    action: str = "add",
    line: int | None = None,
) -> ParsedItem:
    return ParsedItem(name, None if qty is None else Decimal(str(qty)), unit, action, line)  # type: ignore[arg-type]


class ScriptedChat(Chat):
    """A chat whose parser returns fixed items per message."""

    def __init__(self, script: dict[str, list[ParsedItem]]) -> None:
        super().__init__()

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            return script[text]

        self.context = AgentContext("Sharma Store", None, CATALOGUE, understand)

    async def start_order(self) -> None:
        await self.say("hi")
        await self.tap("order")


SCRIPT = {
    "hi": [],
    "1 kg basmati": [_p("basmati rice", 1, "kg")],
    "1 kg sona": [_p("sona masoori rice", 1, "kg")],
    "1 kg sugar": [_p("sugar", 1, "kg")],
    "2 salt": [_p("tata salt", 2)],
    "set rice 2 kg": [_p("basmati rice", 2, "kg", "set", 1)],
    "500 g aur": [_p("sugar", 500, "g", "increase", 1)],
    "2 kg kam": [_p("sugar", 2, "kg", "decrease", 1)],
    "salt hata do": [_p("tata salt", action="remove", line=1)],
    "rice 2 kg kar do": [_p("rice", 2, "kg", "set", None)],
    "dal hata do": [_p("dal", action="remove")],
    "sugar do, dal mat": [_p("sugar", 1, "kg"), _p("dal", action="remove")],
    "2 kg basmati": [_p("basmati rice", 2, "kg")],
    "sugar line 1 set": [_p("sugar", 1, "kg", "set", 1)],
}


@pytest.mark.asyncio
async def test_set_changes_the_line_amount() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("1 kg basmati")
    out = await chat.say("set rice 2 kg")
    assert "Basmati Rice: 2 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_increase_converts_units() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("1 kg sugar")
    out = await chat.say("500 g aur")
    assert "Sugar: 1.5 kg" in bodies(out)


@pytest.mark.asyncio
async def test_decrease_below_zero_removes() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("1 kg sugar")
    out = await chat.say("2 kg kam")
    assert "Sugar:" not in bodies(out)
    assert "cart khali" in bodies(out).lower()


@pytest.mark.asyncio
async def test_remove_drops_the_line() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("2 salt")
    await chat.say("1 kg sugar")
    out = await chat.say("salt hata do")
    assert "Tata Salt" not in bodies(out) and "Sugar: 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_change_without_a_line_asks_which() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("1 kg basmati")
    await chat.say("1 kg sona")
    out = await chat.say("rice 2 kg kar do")
    listing = out[-1]
    assert isinstance(listing, ListMessage)
    assert [r.id for r in listing.rows][:2] == ["l:1", "l:2"]
    out = await chat.tap("l:2")
    assert "Sona Masoori Rice: 2 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_line_and_name_that_disagree_ask_which() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("2 salt")
    await chat.say("1 kg sugar")
    out = await chat.say("sugar line 1 set")  # line 1 is salt, name says sugar
    assert isinstance(out[-1], ListMessage)


@pytest.mark.asyncio
async def test_change_to_a_missing_product_says_not_in_cart() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("2 salt")
    out = await chat.say("dal hata do")
    assert "dal cart mein nahi hai" in bodies(out).lower()


@pytest.mark.asyncio
async def test_remove_of_missing_item_is_silent_when_the_message_also_adds() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("2 salt")
    out = await chat.say("sugar do, dal mat")
    assert "nahi hai" not in bodies(out)
    assert "Sugar: 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_duplicate_add_offers_set_or_add() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("1 kg basmati")
    out = await chat.say("2 kg basmati")
    msg = out[-1]
    assert isinstance(msg, Buttons) and button_ids(msg) == ["dup:set", "dup:add", "skip"]
    assert "Cart mein" in msg.body
    assert all(len(b.title) <= 20 for b in msg.buttons)
    out = await chat.tap("dup:add")
    assert "Basmati Rice: 3 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_duplicate_add_can_set_instead() -> None:
    chat = ScriptedChat(SCRIPT)
    await chat.start_order()
    await chat.say("1 kg basmati")
    await chat.say("2 kg basmati")
    out = await chat.tap("dup:set")
    cart = bodies(out)
    assert "Basmati Rice: 2 × 1 kg" in cart
    assert cart.count("Basmati Rice:") == 1  # set the existing line, no second line


# --- the parser could not read a cart change ------------------------------------------

from maneeo_bot.agent.llm_understand import NotUnderstood  # noqa: E402


class FailingChat(ScriptedChat):
    """Raises NotUnderstood for one message, the way the real parser does on a model failure."""

    def __init__(self, script: dict[str, list[ParsedItem]], fails: str) -> None:
        super().__init__(script)

        async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
            if text == fails:
                raise NotUnderstood(text)
            return script[text]

        self.context = AgentContext("Sharma Store", None, CATALOGUE, understand)


@pytest.mark.asyncio
async def test_not_understood_leaves_the_cart_and_says_so() -> None:
    chat = FailingChat(SCRIPT, fails="salt hata do")
    await chat.start_order()
    await chat.say("2 salt")
    out = await chat.say("salt hata do")
    assert "Samajh nahi aaya, phir se bhejiye" in bodies(out)
    assert "Tata Salt: 2 × 1 kg" in bodies(out)  # cart view again, unchanged


@pytest.mark.asyncio
async def test_not_understood_on_the_first_message_shows_the_opening() -> None:
    chat = FailingChat({}, fails="maggi hata do")
    out = await chat.say("maggi hata do")
    assert "Samajh nahi aaya, phir se bhejiye" in bodies(out)
    assert OPENING in bodies(out)


# --- a new message typed while a question is pending ----------------------------------

PENDING = {
    "hi": [],
    "rice": [_p("rice")],
    "sugar": [_p("sugar")],
    "1 kg sugar bhi": [_p("sugar", 1, "kg")],
    "2 salt": [_p("tata salt", 2)],
    "2 basmati": [_p("basmati rice", 2)],
}


@pytest.mark.asyncio
async def test_new_item_typed_during_product_question_is_added_and_question_returns() -> None:
    chat = ScriptedChat(PENDING)
    await chat.start_order()
    await chat.say("rice")  # ambiguous: which rice?
    out = await chat.say("1 kg sugar bhi")  # not an answer to "which rice"
    assert isinstance(out[-1], ListMessage) and "rice" in out[-1].body.lower()
    basmati = next(r.id for r in out[-1].rows if r.title == "Basmati Rice")
    await chat.tap(basmati)
    out = await chat.say("1 kg")
    cart = bodies(out)
    assert "Basmati Rice: 1 × 1 kg" in cart and "Sugar: 1 kg" in cart


@pytest.mark.asyncio
async def test_new_item_typed_during_amount_question_is_not_read_as_the_amount() -> None:
    chat = ScriptedChat(PENDING)
    await chat.start_order()
    await chat.say("sugar")  # Kitna Sugar?
    out = await chat.say("2 salt")  # a new item, not "2" for sugar
    assert "Kitna Sugar" in bodies(out)
    out = await chat.say("500 g")
    cart = bodies(out)
    assert "Sugar: 500 g" in cart and "Tata Salt: 2 × 1 kg" in cart


@pytest.mark.asyncio
async def test_new_item_typed_during_size_question_is_added_and_question_returns() -> None:
    chat = ScriptedChat(PENDING)
    await chat.start_order()
    out = await chat.say("2 basmati")  # which size?
    assert isinstance(out[-1], ListMessage)
    out = await chat.say("2 salt")
    assert isinstance(out[-1], ListMessage) and "size" in out[-1].body.lower()
    five = next(r.id for r in out[-1].rows if r.title == "5 kg")
    out = await chat.tap(five)
    cart = bodies(out)
    assert "Basmati Rice: 2 × 5 kg" in cart and "Tata Salt: 2 × 1 kg" in cart


# --- review fixes -------------------------------------------------------------------

REVIEW = {
    "hi": [],
    "rice": [_p("rice")],
    "sugar": [_p("sugar")],
    "2 salt": [_p("tata salt", 2)],
    "1 kg basmati": [_p("basmati rice", 1, "kg")],
    "2 kg basmati": [_p("basmati rice", 2, "kg")],
    "1 kg sona": [_p("sona masoori rice", 1, "kg")],
    "700 g basmati": [_p("basmati rice", 700, "g")],
    "dal line 1 hata do": [_p("dal", action="remove", line=1)],
    "rice 2 kg kar do": [_p("rice", 2, "kg", "set", None)],
    "basmati 1 kg": [_p("basmati rice", 1, "kg")],
    "rehne do": [],
}


@pytest.mark.asyncio
async def test_line_and_name_that_disagree_ask_even_with_one_line() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    await chat.say("1 kg basmati")
    out = await chat.say("dal line 1 hata do")  # line 1 is basmati, the name says dal
    assert isinstance(out[-1], ListMessage)
    out = await chat.tap("none")
    assert "Basmati Rice: 1 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_not_understood_during_a_question_asks_the_question_again() -> None:
    chat = FailingChat(REVIEW, fails="2 salt")
    await chat.start_order()
    await chat.say("sugar")  # Kitna Sugar?
    out = await chat.say("2 salt")  # a new message, and the model fails on it
    assert "Samajh nahi aaya, phir se bhejiye" in bodies(out)
    assert "Kitna Sugar" in bodies(out)
    out = await chat.say("1 kg")
    assert "Sugar: 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_rehne_do_is_not_read_as_two() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    await chat.say("sugar")  # Kitna Sugar?
    out = await chat.say("rehne do")
    assert "Sugar: 2 kg" not in bodies(out)


@pytest.mark.asyncio
async def test_retyped_choice_with_an_amount_answers_the_question() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    await chat.say("rice")  # which rice?
    out = await chat.say("basmati 1 kg")
    assert "Basmati Rice: 1 × 1 kg" in bodies(out)
    assert "place_order" in button_ids(out[-1])


@pytest.mark.asyncio
async def test_new_item_typed_at_the_pack_question_is_added_and_question_returns() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    out = await chat.say("700 g basmati")  # no 700 g pack: which?
    fit = next(i for i in button_ids(out[-1]) if i.startswith("fit:"))
    out = await chat.say("2 salt")
    assert fit in button_ids(out[-1])
    out = await chat.tap(fit)
    cart = bodies(out)
    assert "Basmati Rice: 1 × 1 kg" in cart and "Tata Salt: 2 × 1 kg" in cart


@pytest.mark.asyncio
async def test_new_item_typed_at_the_duplicate_question_is_added_and_question_returns() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    await chat.say("1 kg basmati")
    await chat.say("2 kg basmati")
    out = await chat.say("2 salt")
    assert "dup:add" in button_ids(out[-1])
    out = await chat.tap("dup:add")
    cart = bodies(out)
    assert "Basmati Rice: 3 × 1 kg" in cart and "Tata Salt: 2 × 1 kg" in cart


@pytest.mark.asyncio
async def test_duplicate_question_can_be_skipped() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    await chat.say("1 kg basmati")
    await chat.say("2 kg basmati")
    out = await chat.tap("skip")
    assert "Basmati Rice: 1 × 1 kg" in bodies(out)


@pytest.mark.asyncio
async def test_new_item_typed_at_the_line_question_is_added_and_question_returns() -> None:
    chat = ScriptedChat(REVIEW)
    await chat.start_order()
    await chat.say("1 kg basmati")
    await chat.say("1 kg sona")
    await chat.say("rice 2 kg kar do")  # which line?
    out = await chat.say("2 salt")
    assert isinstance(out[-1], ListMessage)
    out = await chat.tap("l:2")
    cart = bodies(out)
    assert "Sona Masoori Rice: 2 × 1 kg" in cart and "Tata Salt: 2 × 1 kg" in cart
