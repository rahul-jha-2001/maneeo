import dataclasses
import uuid

from langgraph.checkpoint.memory import InMemorySaver

from src.bot.agent.catalog_view import OptionView, ProductView
from src.bot.agent.graph import AgentContext
from src.bot.agent.messages import Buttons, Outgoing
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming
from tests.bot.fake_retail import FakeRetail

SALT_OPTION = OptionView(uuid.uuid4(), "1 kg", 2800, "fixed", 1000, 1000)
SALT = ProductView(uuid.uuid4(), "Tata Salt", True, (SALT_OPTION,), "gram")


def bodies(out: list[Outgoing]) -> str:
    return "\n".join(m.body for m in out if hasattr(m, "body"))


def ids(msg: Outgoing) -> list[str]:
    return [b.id for b in msg.buttons] if isinstance(msg, Buttons) else []


class Chat:
    def __init__(self, api: FakeRetail, last_address: str | None = None) -> None:
        self.api = api
        self.runner = AgentRunner(InMemorySaver())
        self.context = AgentContext(
            "Sharma Store",
            "Asha",
            [SALT],
            phone="+919800000001",
            orders=api,
            last_delivery_address=last_address,
        )

    async def say(self, text: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("text", text), self.context)

    async def tap(self, id: str) -> list[Outgoing]:
        return await self.runner.handle("t1", Incoming("reply", id=id), self.context)

    async def to_fulfilment(self) -> list[Outgoing]:
        await self.say("hi")
        await self.tap("order")
        await self.say("1 tata salt")
        return await self.tap("place_order")


async def test_pickup_order_is_placed_after_confirm() -> None:
    api = FakeRetail(uuid.uuid4())
    chat = Chat(api)
    out = await chat.to_fulfilment()
    assert ids(out[-1]) == ["pickup", "delivery"]
    out = await chat.tap("pickup")
    text = bodies(out)
    assert "Pickup" in text and "Payment: shop par cash/UPI" in text
    assert "Cash on delivery" not in text
    out = await chat.tap("confirm")
    assert bodies(out) == "Order #1 placed. Shop confirm karegi."
    assert len(api.calls) == 1
    order, _key = api.calls[0]
    assert order.fulfilment == "pickup" and order.expected_total_paise == 2800
    assert order.customer_phone == "+919800000001" and order.customer_name == "Asha"


async def test_new_customer_is_asked_for_name_before_confirmation() -> None:
    api = FakeRetail(uuid.uuid4())
    chat = Chat(api)
    chat.context = dataclasses.replace(chat.context, customer_name=None)
    await chat.to_fulfilment()

    out = await chat.tap("pickup")
    assert "naam" in bodies(out).lower()
    assert "Order summary" not in bodies(out)
    assert api.calls == []

    out = await chat.say("9977636633")
    assert "naam" in bodies(out).lower()
    assert api.calls == []

    out = await chat.say("  Rahul Jha  ")
    assert "Rahul Jha" in bodies(out)
    assert "Order summary" in bodies(out)
    assert api.calls == []

    out = await chat.tap("confirm")
    assert "Order #1 placed" in bodies(out)
    assert api.calls[0][0].customer_name == "Rahul Jha"


async def test_delivery_asks_for_new_customer_name_after_address() -> None:
    chat = Chat(FakeRetail(uuid.uuid4()))
    chat.context = dataclasses.replace(chat.context, customer_name=None)
    await chat.to_fulfilment()
    await chat.tap("delivery")

    out = await chat.say("B-12, Sector 5")
    assert "naam" in bodies(out).lower()
    assert "Order summary" not in bodies(out)

    out = await chat.say("Asha")
    assert "Order summary" in bodies(out)
    assert "B-12, Sector 5" in bodies(out)
    await chat.tap("confirm")
    assert chat.api.calls[0][0].customer_name == "Asha"
    assert chat.api.calls[0][0].delivery_address == "B-12, Sector 5"


async def test_name_is_kept_when_new_customer_changes_cart_before_confirming() -> None:
    chat = Chat(FakeRetail(uuid.uuid4()))
    chat.context = dataclasses.replace(chat.context, customer_name=None)
    await chat.to_fulfilment()
    await chat.tap("pickup")
    await chat.say("Asha")
    await chat.tap("change")
    await chat.tap("place_order")

    out = await chat.tap("pickup")
    assert "Order summary" in bodies(out)
    assert "Name: Asha" in bodies(out)
    assert "naam" not in bodies(out).lower()


async def test_delivery_offers_the_last_address() -> None:
    chat = Chat(FakeRetail(uuid.uuid4()), last_address="Flat 2")
    await chat.to_fulfilment()
    out = await chat.tap("delivery")
    assert "same_address" in ids(out[-1])
    out = await chat.tap("same_address")
    assert "Flat 2" in bodies(out)


async def test_delivery_takes_a_typed_address() -> None:
    chat = Chat(FakeRetail(uuid.uuid4()))
    await chat.to_fulfilment()
    await chat.tap("delivery")
    out = await chat.say("B-12, Sector 5")
    assert "B-12, Sector 5" in bodies(out)
    assert "Cash on delivery" in bodies(out) and "shop par" not in bodies(out)
    await chat.tap("confirm")
    assert chat.api.calls[0][0].delivery_address == "B-12, Sector 5"


async def test_confirm_twice_places_once() -> None:
    api = FakeRetail(uuid.uuid4())
    chat = Chat(api)
    await chat.to_fulfilment()
    await chat.tap("pickup")
    await chat.tap("confirm")
    await chat.tap("confirm")  # a retried tap starts a fresh conversation
    assert len({key for _, key in api.calls}) == 1
    assert len(api.placed) == 1


async def test_changed_total_shows_new_summary_then_places() -> None:
    api = FakeRetail(uuid.uuid4())
    api.change_total_once(
        3000,
        [
            {
                "product_id": str(SALT.id),
                "selling_option_id": str(SALT_OPTION.id),
                "unit_price_paise": 3000,
                "priced_base_quantity": 1000,
                "line_total_paise": 3000,
            }
        ],
    )
    chat = Chat(api)
    await chat.to_fulfilment()
    await chat.tap("pickup")
    out = await chat.tap("confirm")
    text = bodies(out)
    assert "Kuch daam badal gaye hain." in text and "₹30" in text and "₹28 → ₹30" in text
    await chat.tap("confirm")
    assert [c[0].expected_total_paise for c in api.calls] == [2800, 3000]
    assert api.calls[0][1] == api.calls[1][1]
    assert len(api.placed) == 1


async def test_out_of_stock_line_goes_back_to_cart() -> None:
    api = FakeRetail(uuid.uuid4())
    chat = Chat(api)
    await chat.to_fulfilment()
    chat.context = dataclasses.replace(
        chat.context, catalogue=[dataclasses.replace(SALT, in_stock=False)]
    )
    out = await chat.tap("pickup")
    assert "Tata Salt abhi available nahi hai" in bodies(out)
    assert api.calls == []


async def test_change_goes_back_to_cart() -> None:
    chat = Chat(FakeRetail(uuid.uuid4()))
    await chat.to_fulfilment()
    await chat.tap("pickup")
    out = await chat.tap("change")
    assert "place_order" in ids(out[-1])


async def test_backend_down_at_confirm_says_so_and_asks_again() -> None:
    api = FakeRetail(uuid.uuid4())
    api.down = True
    chat = Chat(api)
    await chat.to_fulfilment()
    await chat.tap("pickup")
    out = await chat.tap("confirm")
    assert "Abhi system mein dikkat hai, thodi der baad try karein" in bodies(out)
    assert "confirm" in ids(out[-1])
    api.down = False
    out = await chat.tap("confirm")
    assert "Order #1 placed" in bodies(out)


def _order(number: int, status: str, total: int = 2800, bill: int | None = None):  # type: ignore[no-untyped-def]
    from datetime import UTC, datetime

    from src.bot.retail.schemas import BotOrder

    return BotOrder(
        id=uuid.uuid4(),
        number=number,
        status=status,
        fulfilment="pickup",
        delivery_address=None,
        status_reason=None,
        placed_total_paise=total,
        bill_total_paise=bill,
        created_at=datetime.now(UTC),
        lines=[],
    )


async def test_track_order_lists_open_orders() -> None:
    api = FakeRetail(uuid.uuid4())
    api.open_orders = [_order(3, "placed"), _order(4, "packed", bill=3000)]
    chat = Chat(api)
    await chat.say("hi")
    out = await chat.tap("track_order")
    text = bodies(out)
    assert "#3 · Shop confirm karegi · ₹28" in text
    assert "#4 · Pack ho gaya · ₹30" in text
    assert "order" in ids(out[-1])  # the greeting again


async def test_past_orders_empty() -> None:
    chat = Chat(FakeRetail(uuid.uuid4()))
    await chat.say("hi")
    out = await chat.tap("past_orders")
    assert "Abhi tak koi order nahi." in bodies(out)


async def test_track_order_with_backend_down_says_so() -> None:
    api = FakeRetail(uuid.uuid4())
    api.down = True
    chat = Chat(api)
    await chat.say("hi")
    out = await chat.tap("track_order")
    assert "Abhi system mein dikkat hai" in bodies(out)


async def test_rejected_order_replies_and_does_not_park_the_thread() -> None:
    from src.bot.retail.port import RetailRefused

    api = FakeRetail(uuid.uuid4())
    api.reject = RetailRefused(code="product_inactive")
    chat = Chat(api)
    await chat.to_fulfilment()
    await chat.tap("pickup")
    out = await chat.tap("confirm")
    assert "Ye order abhi place nahi ho saka, cart dobara dekhiye." in bodies(out)
    assert "place_order" in ids(out[-1])  # back at the cart
    out = await chat.say("hi")  # must not raise
    assert out
