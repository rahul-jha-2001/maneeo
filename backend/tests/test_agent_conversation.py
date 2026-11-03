import uuid

import pytest
from langgraph.checkpoint.memory import InMemorySaver

from src.agent.catalog_view import OptionView, ProductView
from src.agent.graph import AgentContext
from src.agent.messages import Buttons, ListMessage, Outgoing, Text
from src.agent.runner import AgentRunner
from src.agent.types import Incoming

SALT = ProductView(uuid.uuid4(), "Tata Salt", True, (OptionView(uuid.uuid4(), "1 kg", 2800),))
RICE_A = ProductView(
    uuid.uuid4(),
    "Basmati Rice",
    True,
    (OptionView(uuid.uuid4(), "1 kg", 9000), OptionView(uuid.uuid4(), "5 kg", 42000)),
)
RICE_B = ProductView(
    uuid.uuid4(), "Sona Masoori Rice", True, (OptionView(uuid.uuid4(), "1 kg", 6000),)
)
OOS = ProductView(uuid.uuid4(), "Fresh Milk", False, (OptionView(uuid.uuid4(), "1 l", 6000),))
CATALOGUE = [SALT, RICE_A, RICE_B, OOS]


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


@pytest.mark.asyncio
async def test_new_customer_sees_only_order_button() -> None:
    out = await Chat().say("hi")
    msg = out[0]
    assert isinstance(msg, Buttons)
    assert [b.id for b in msg.buttons] == ["order"]
    assert "Sharma Store" in msg.body


@pytest.mark.asyncio
async def test_returning_customer_gets_name_and_three_buttons() -> None:
    out = await Chat("Asha").say("hello")
    msg = out[0]
    assert isinstance(msg, Buttons)
    assert "Asha" in msg.body
    assert [b.id for b in msg.buttons] == ["order", "past_orders", "track_order"]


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


@pytest.mark.asyncio
async def test_direct_single_option_item_goes_straight_into_basket() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("2 tata salt")
    assert any(isinstance(m, Buttons) and "2 × Tata Salt" in m.body for m in out)
    assert "₹56" in bodies(out)


@pytest.mark.asyncio
async def test_ambiguous_item_asks_which_product_then_which_option() -> None:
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
    options = out[-1]
    assert isinstance(options, ListMessage)
    assert [r.title for r in options.rows] == ["1 kg", "5 kg"]

    out = await chat.tap(options.rows[1].id)
    assert "Basmati Rice (5 kg)" in bodies(out)
    assert "₹420" in bodies(out)


@pytest.mark.asyncio
async def test_multi_item_message_resolves_one_question_at_a_time() -> None:
    chat = Chat()
    await chat.start_order()
    out = await chat.say("tata salt, rice")
    assert isinstance(out[-1], ListMessage)  # asking about rice
    rice = next(r for r in out[-1].rows if r.title == "Sona Masoori Rice")
    out = await chat.tap(rice.id)
    review = bodies(out)
    assert "Tata Salt" in review and "Sona Masoori Rice" in review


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
    out = await chat.say("fresh milk")
    assert "out of stock" in bodies(out).lower()
    assert not any(isinstance(m, Buttons) and "Your basket" in m.body for m in out)


@pytest.mark.asyncio
async def test_none_of_these_skips_the_item() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("rice")
    out = await chat.tap("none")
    assert "basket is empty" in bodies(out).lower()


@pytest.mark.asyncio
async def test_invalid_pick_re_asks_the_same_question() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("rice")
    out = await chat.tap("p:not-a-product")
    assert "pick one" in bodies(out).lower()
    assert isinstance(out[-1], ListMessage)


@pytest.mark.asyncio
async def test_confirm_moves_to_fulfilment_and_next_message_restarts() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("tata salt")
    out = await chat.tap("confirm")
    assert "pickup or delivery" in bodies(out)
    out = await chat.say("hi again")
    assert isinstance(out[0], Buttons)  # fresh conversation, empty basket
    await chat.tap("order")
    out = await chat.say("tata salt")
    assert "Total: ₹28" in bodies(out)


@pytest.mark.asyncio
async def test_add_more_keeps_basket() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("tata salt")
    await chat.tap("add_more")
    out = await chat.say("2 basmati rice")
    out = await chat.tap(next(r.id for r in out[-1].rows if r.title == "1 kg"))  # type: ignore[union-attr]
    review = bodies(out)
    assert "Tata Salt" in review and "Basmati Rice" in review


# --- first message already contains the order -------------------------------------


@pytest.mark.asyncio
async def test_first_message_with_a_list_skips_the_order_button() -> None:
    out = await Chat().say("2 tata salt")
    assert not any(isinstance(m, Buttons) and "What would you like to do" in m.body for m in out)
    assert "2 × Tata Salt" in bodies(out)


@pytest.mark.asyncio
async def test_returning_customer_with_a_list_is_greeted_by_name_without_the_menu() -> None:
    out = await Chat("Asha").say("2 tata salt")
    assert "Asha" in bodies(out)
    assert "2 × Tata Salt" in bodies(out)


@pytest.mark.asyncio
async def test_plain_greeting_still_shows_the_menu() -> None:
    out = await Chat().say("hello there")
    assert isinstance(out[0], Buttons) and "What would you like to do" in out[0].body


@pytest.mark.asyncio
async def test_first_message_with_unknown_words_only_shows_the_menu() -> None:
    out = await Chat().say("laptop")
    assert isinstance(out[-1], Buttons) and "What would you like to do" in out[-1].body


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
    assert isinstance(out[-1], ListMessage)
    assert [r.title for r in out[-1].rows] == ["1 kg", "5 kg"]  # now asking the size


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
    assert "1 × Tata Salt" in bodies(out)


@pytest.mark.asyncio
async def test_skip_button_drops_an_unknown_item() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("laptop, tata salt")
    out = await chat.tap("skip")
    review = bodies(out)
    assert "Tata Salt" in review and "laptop" not in review.split("Your basket")[-1]


@pytest.mark.asyncio
async def test_retyping_gives_up_after_two_tries() -> None:
    chat = Chat()
    await chat.start_order()
    await chat.say("laptop")
    await chat.say("xyzzy")
    out = await chat.say("qwerty")
    assert "skipping" in bodies(out).lower()
