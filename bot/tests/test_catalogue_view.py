"""Available stock in the catalogue view, and capping amounts to it."""

import uuid

from langgraph.checkpoint.memory import InMemorySaver

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.graph import AgentContext
from maneeo_bot.agent.messages import Buttons, Outgoing
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming
from maneeo_bot.api_types import BotCatalogue, BotOption, BotProduct
from maneeo_bot.catalogue import to_product_views


def make_product(available: int, kind: str = "fixed", size: int = 1000) -> BotProduct:
    return BotProduct(
        id=uuid.uuid4(),
        name="Basmati Rice",
        base_unit="gram",
        available_base_quantity=available,
        options=[
            BotOption(
                id=uuid.uuid4(),
                label="1 kg",
                kind=kind,
                price_paise=9000,
                base_units_per_input_unit=size,
                priced_base_quantity=size,
            )
        ],
    )


def test_to_product_views_maps_available_and_in_stock() -> None:
    out = to_product_views(
        BotCatalogue(
            catalog_revision=1, stock_revision=1, products=[make_product(0), make_product(2500)]
        )
    )
    assert out[0].in_stock is False and out[0].available_base_quantity == 0
    assert out[1].in_stock is True and out[1].available_base_quantity == 2500


class Chat:
    def __init__(self, product: ProductView, available: int) -> None:
        self.runner = AgentRunner(InMemorySaver())
        self.context = AgentContext("Sharma Store", None, [product])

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


async def test_amount_above_available_is_capped_for_loose() -> None:
    loose = ProductView(
        uuid.uuid4(),
        "Sugar",
        True,
        (OptionView(uuid.uuid4(), "per kg", 4500, "measured", 1000, 1000),),
        "gram",
        available_base_quantity=2000,
    )
    chat = Chat(loose, 2000)
    await chat.start_order()
    out = await chat.say("5 kg sugar")
    msg = out[-1]
    assert isinstance(msg, Buttons)
    assert "Sugar sirf 2 kg available hai" in msg.body
    assert "cap_ok" in button_ids(msg) and "skip" in button_ids(msg)

    out = await chat.tap("cap_ok")
    cart = bodies(out)
    assert "Sugar: 2 kg" in cart


async def test_packs_are_capped_to_whole_packs() -> None:
    rice = ProductView(
        uuid.uuid4(),
        "Basmati Rice",
        True,
        (OptionView(uuid.uuid4(), "1 kg", 9000, "fixed", 1000, 1000),),
        "gram",
        available_base_quantity=2500,
    )
    chat = Chat(rice, 2500)
    await chat.start_order()
    out = await chat.say("4 packet basmati")
    msg = out[-1]
    assert isinstance(msg, Buttons)
    assert "Basmati Rice sirf 2 × 1 kg available hai" in msg.body
    out = await chat.tap("cap_ok")
    assert "Basmati Rice: 2 × 1 kg" in bodies(out)


async def test_skip_drops_the_item() -> None:
    loose = ProductView(
        uuid.uuid4(),
        "Sugar",
        True,
        (OptionView(uuid.uuid4(), "per kg", 4500, "measured", 1000, 1000),),
        "gram",
        available_base_quantity=2000,
    )
    chat = Chat(loose, 2000)
    await chat.start_order()
    await chat.say("5 kg sugar")
    out = await chat.tap("skip")
    # The cart is unchanged: still empty, and the customer is asked again.
    assert "Aapka cart" in bodies(out) or "khali" in bodies(out)
