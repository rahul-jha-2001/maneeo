import asyncio
import os
from decimal import Decimal
from typing import Any

import pytest

from maneeo_bot.agent.llm_understand import (
    LlmItem,
    LlmOrder,
    LlmUnderstander,
    NotUnderstood,
    llm_configured,
)
from maneeo_bot.agent.parser import ParsedItem


class FakeModel:
    """Stands in for a structured-output chat model."""

    def __init__(self, result: LlmOrder | Exception) -> None:
        self.result = result
        self.calls: list[Any] = []

    async def ainvoke(self, messages: Any) -> LlmOrder:
        self.calls.append(messages)
        if isinstance(self.result, Exception):
            raise self.result
        return self.result


@pytest.mark.asyncio
async def test_maps_model_items_to_parsed_items() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="aadha kilo chawal", name="Rice", quantity=0.5, unit="kg"),
                LlmItem(said="3 parle-g", name="Parle-G", quantity=3, unit=None),
                LlmItem(said="namak", name="Salt", quantity=None, unit=None),
            ]
        )
    )
    items = await LlmUnderstander(model)("aadha kilo chawal, 3 parle-g, namak")
    assert items == [
        ParsedItem("rice", Decimal("0.5"), "kg"),
        ParsedItem("parle-g", Decimal(3), None),
        ParsedItem("salt", None, None),
    ]


@pytest.mark.asyncio
async def test_message_is_sent_to_the_model() -> None:
    model = FakeModel(LlmOrder(items=[]))
    await LlmUnderstander(model)("2 kg rice")
    assert "2 kg rice" in str(model.calls[0])


@pytest.mark.asyncio
async def test_model_failure_falls_back_to_the_plain_parser() -> None:
    items = await LlmUnderstander(FakeModel(TimeoutError("slow")))("2 kg rice")
    assert items == [ParsedItem("rice", Decimal(2), "kg")]


@pytest.mark.asyncio
async def test_slow_model_times_out_and_falls_back() -> None:
    class Slow:
        async def ainvoke(self, input: Any, /) -> LlmOrder:
            await asyncio.sleep(5)
            return LlmOrder(items=[])

    items = await LlmUnderstander(Slow(), timeout_seconds=0.05)("2 kg rice")
    assert items == [ParsedItem("rice", Decimal(2), "kg")]


@pytest.mark.asyncio
async def test_junk_from_the_model_is_dropped() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="1 thing", name="  ", quantity=1, unit=None),
                LlmItem(said="oil", name="oil", quantity=-2, unit=None),
                LlmItem(said="kg sugar", name="sugar", quantity=0, unit="kg"),
            ]
        )
    )
    items = await LlmUnderstander(model)("1 thing, oil, kg sugar")
    assert items == [ParsedItem("oil", None, None), ParsedItem("sugar", None, "kg")]


@pytest.mark.asyncio
async def test_empty_model_answer_means_nothing_understood() -> None:
    assert await LlmUnderstander(FakeModel(LlmOrder(items=[])))("how are you") == []


# Paid calls to the real model: run only on request, even when a key is in bot/.env.
@pytest.mark.skipif(
    not (llm_configured() and os.environ.get("RUN_LLM_TESTS") == "1"),
    reason="calls the real LLM: set RUN_LLM_TESTS=1 and the provider key",
)
@pytest.mark.parametrize(
    ("message", "expected"),
    [
        ("aadha kilo chawal aur ek litre tel", [("rice", "0.5", "kg"), ("oil", "1", "l")]),
        ("2 parle-g and 1 tata salt", [("parle-g", "2", None), ("tata salt", "1", None)]),
        ("bhaiya 3 packet maggi bhej do", [("maggi", "3", "pc")]),
        ("500 gram chawal, ek pao besan", [("rice", "500", "g"), ("besan", "0.25", "kg")]),
        ("50 rupaye ka tel aur 2 pudiya haldi", [("oil", "50", "rs"), ("turmeric", "2", "pc")]),
        ("ek joda cell", [("cell", "2", "pc")]),
        ("2 parle G aur 2 jim jam", [("parle-g", "2", None), ("jim jam", "2", None)]),
        ("good morning", []),
    ],
)
@pytest.mark.asyncio
async def test_real_model_reads_messy_messages(
    message: str, expected: list[tuple[str, str | None, str | None]]
) -> None:
    from maneeo_bot.agent.llm_understand import build_understander

    items = await build_understander()(message)
    got = [(i.text, str(i.quantity) if i.quantity is not None else None, i.unit) for i in items]
    assert got == [(n, q, u) for n, q, u in expected]


@pytest.mark.asyncio
async def test_placeholder_names_are_dropped() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="ok", name="unknown"),
                LlmItem(said="ok", name="Item"),
                LlmItem(said="ok", name="n/a"),
            ]
        )
    )
    assert await LlmUnderstander(model)("ok 👍") == []


@pytest.mark.asyncio
async def test_exact_duplicates_are_collapsed() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="ek packet namak", name="salt", quantity=1, unit="pc"),
                LlmItem(said="ek packet namak", name="salt", quantity=1, unit="pc"),
            ]
        )
    )
    assert await LlmUnderstander(model)("ek packet namak") == [ParsedItem("salt", Decimal(1), "pc")]


@pytest.mark.asyncio
async def test_a_bare_repeat_of_a_detailed_item_is_dropped() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="ek packet namak", name="salt", quantity=1, unit="pc"),
                LlmItem(said="namak", name="salt"),
                LlmItem(said="rice", name="rice"),
            ]
        )
    )
    items = await LlmUnderstander(model)("ek packet namak aur rice")
    assert [(i.text, i.quantity) for i in items] == [("salt", Decimal(1)), ("rice", None)]


@pytest.mark.asyncio
async def test_same_product_with_different_quantities_is_kept() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="1 litre milk", name="milk", quantity=1, unit="l"),
                LlmItem(said="500 ml milk", name="milk", quantity=500, unit="ml"),
            ]
        )
    )
    assert len(await LlmUnderstander(model)("1 litre milk and 500 ml milk")) == 2


@pytest.mark.asyncio
async def test_item_whose_words_are_not_in_the_message_is_dropped() -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said="rice", name="rice", quantity=None, unit=None)]))
    assert await LlmUnderstander(model)("same as last time") == []


@pytest.mark.asyncio
async def test_guessed_quantity_is_removed() -> None:
    model = FakeModel(
        LlmOrder(items=[LlmItem(said="@kg chawal", name="rice", quantity=1, unit="kg")])
    )
    assert await LlmUnderstander(model)("@kg chawal") == [ParsedItem("rice", None, "kg")]


@pytest.mark.asyncio
async def test_same_words_listed_twice_under_two_names_keep_the_first() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="1 kg atta", name="flour", quantity=1, unit="kg"),
                LlmItem(said="1 kg atta", name="atta", quantity=1, unit="kg"),
            ]
        )
    )
    items = await LlmUnderstander(model)("bhaiya 1 kg atta bhej dena")
    assert items == [ParsedItem("flour", Decimal(1), "kg")]


@pytest.mark.asyncio
async def test_pasted_json_alone_returns_nothing_without_calling_the_model() -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said="rice", name="rice")]))
    assert await LlmUnderstander(model)('[{"item": "rice", "kg": 5}]') == []
    assert model.calls == []


@pytest.mark.asyncio
async def test_model_never_sees_pasted_json() -> None:
    model = FakeModel(LlmOrder(items=[]))
    await LlmUnderstander(model)('{"item":"ghee","qty":100} aur 2 kg aloo')
    _, customer_text = model.calls[0][1]  # (system prompt, customer message)
    assert "ghee" not in customer_text and "2 kg aloo" in customer_text


@pytest.mark.asyncio
async def test_item_quoted_from_pasted_json_fails_grounding() -> None:
    model = FakeModel(
        LlmOrder(
            items=[LlmItem(said="2 kg everest namak", name="everest salt", quantity=2, unit="kg")]
        )
    )
    assert await LlmUnderstander(model)('{"items": ["2 kg everest namak"]} dekho') == []


# --- cart actions -------------------------------------------------------------------

CART = [
    {"line": 1, "name": "Basmati Rice", "option": "1 kg", "amount": "1 × 1 kg", "last": False},
    {
        "line": 2,
        "name": "Maggi Noodles",
        "option": "1 packet",
        "amount": "2 × 1 packet",
        "last": True,
    },
]


@pytest.mark.asyncio
async def test_actions_and_lines_pass_through() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="maggi hata do", action="remove", line=2, name="maggi"),
                LlmItem(
                    said="chawal 2 kg", action="set", line=1, name="rice", quantity=2, unit="kg"
                ),
            ]
        )
    )
    items = await LlmUnderstander(model)("maggi hata do aur chawal 2 kg kar do", CART)
    assert [(i.action, i.line, i.quantity) for i in items] == [
        ("remove", 2, None),
        ("set", 1, Decimal(2)),
    ]


@pytest.mark.asyncio
async def test_remove_never_carries_an_amount() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(
                    said="2 kg chawal hata do",
                    action="remove",
                    line=1,
                    name="rice",
                    quantity=2,
                    unit="kg",
                )
            ]
        )
    )
    [item] = await LlmUnderstander(model)("2 kg chawal hata do", CART)
    assert (item.quantity, item.unit) == (None, None)


@pytest.mark.asyncio
async def test_cart_is_sent_but_only_the_message_is_grounded() -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said="basmati rice", name="basmati rice")]))
    assert (
        await LlmUnderstander(model)("ek maggi aur", CART) == []
    )  # cart words are not in the message
    assert "Basmati Rice" in str(model.calls[0][1])


@pytest.mark.asyncio
async def test_failure_on_a_change_message_raises_not_understood() -> None:
    with pytest.raises(NotUnderstood):
        await LlmUnderstander(FakeModel(TimeoutError()))("maggi hata do", CART)


@pytest.mark.asyncio
async def test_failure_on_a_plain_add_still_falls_back() -> None:
    items = await LlmUnderstander(FakeModel(TimeoutError()))("2 kg rice", CART)
    assert [(i.text, i.action) for i in items] == [("rice", "add")]


@pytest.mark.asyncio
async def test_a_remove_is_not_swallowed_by_an_add_of_the_same_product() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="1 kg aloo", action="add", name="potato", quantity=1, unit="kg"),
                LlmItem(said="aloo hata do", action="remove", line=1, name="potato"),
            ]
        )
    )
    items = await LlmUnderstander(model)("1 kg aloo, purana aloo hata do", CART)
    assert [i.action for i in items] == ["add", "remove"]


@pytest.mark.asyncio
async def test_a_remove_without_a_removal_word_is_dropped() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="2 kg aloo", action="add", name="potato", quantity=2, unit="kg"),
                LlmItem(said="tamatar kitne ka hai", action="remove", name="tomato"),
                LlmItem(said="delivery kab tak", action="remove", name="delivery"),
            ]
        )
    )
    items = await LlmUnderstander(model)(
        "2 kg aloo bhejo, aur tamatar kitne ka hai? delivery kab tak?"
    )
    # the tomato is a price question, never a remove; delivery is not a product
    assert [(i.text, i.action) for i in items] == [("potato", "add"), ("tomato", "ask")]


@pytest.mark.asyncio
async def test_a_remove_with_a_removal_word_is_kept() -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said="no milk", action="remove", name="milk")]))
    [item] = await LlmUnderstander(model)("no milk today, just bread")
    assert (item.text, item.action) == ("milk", "remove")


@pytest.mark.asyncio
async def test_set_or_increase_on_an_empty_cart_is_an_add() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(
                    said="atta saadhe 2 kg", action="set", name="flour", quantity=2.5, unit="kg"
                )
            ]
        )
    )
    [item] = await LlmUnderstander(model)("atta saadhe 2 kg rakh lo", [])
    assert (item.action, item.line, item.quantity) == ("add", None, Decimal("2.5"))


@pytest.mark.asyncio
async def test_words_that_are_never_products_are_dropped() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="2 litre doodh", name="milk", quantity=2, unit="l"),
                LlmItem(said="bill", name="bill"),
                LlmItem(said="delivery", name="delivery"),
                LlmItem(said="namaste", name="namaste"),
            ]
        )
    )
    items = await LlmUnderstander(model)("namaste, 2 litre doodh bhejo, bill aur delivery?")
    assert [i.text for i in items] == ["milk"]


@pytest.mark.parametrize(
    ("message", "said", "kept"),
    [
        ("2 kg aloo bhejo, aur tamatar kitne ka hai?", "tamatar", False),
        ("atta 10 kg bhejo, aur batao ghee ka rate", "ghee", False),
        ("1 kg cheeni bhejo, 1 kg chai patti kitne ki hai?", "1 kg chai patti", False),
        ("500 g paneer ka rate kya hai", "500 g paneer", False),
        ("kya 2 kg chini bhej sakte ho?", "2 kg chini", True),
        ("paneer hai kya? 1 kg chawal toh bhej hi do", "1 kg chawal", True),
        ("2 kg aloo bhejo, aur tamatar kitne ka hai?", "2 kg aloo", True),
        ("दो किलो चीनी कितने की है", "दो किलो चीनी", False),  # "दो" here is "two"
        ("चावल 2 किलो भेजो, दाल कितने की है?", "चावल 2 किलो", True),
    ],
)
@pytest.mark.asyncio
async def test_an_item_in_a_question_clause_without_an_order_word_is_a_question(
    message: str, said: str, kept: bool
) -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said=said, name="x item")]))
    [item] = await LlmUnderstander(model)(message)
    assert item.action == ("add" if kept else "ask")
    if not kept:
        assert (item.quantity, item.unit) == (None, None)


@pytest.mark.parametrize(
    "message",
    [
        "chawal 2 kg kar do",
        "maggi nikal do",
        "maggi nikalo",
        "maggi nikaal do",
        "maggi rehne do",
        "maggi ghata do",
        "चावल बढ़ा दो",
    ],
)
@pytest.mark.asyncio
async def test_failure_on_any_change_word_raises_not_understood(message: str) -> None:
    with pytest.raises(NotUnderstood):
        await LlmUnderstander(FakeModel(TimeoutError()))(message, CART)


@pytest.mark.parametrize(
    ("message", "said", "kg"),
    [
        (
            "toh woh kya hai ki ghar mein mehmaan aa rahe hain toh paanch kilo atta aur do "
            "litre doodh chahiye",
            "paanch kilo atta",
            5,
        ),
        ("2 kg chawal kitne ka padega, bhej do", "2 kg chawal", 2),
    ],
)
@pytest.mark.asyncio
async def test_an_item_with_an_amount_ordered_by_a_later_clause_is_kept(
    message: str, said: str, kg: float
) -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said=said, name="x item", quantity=kg, unit="kg")]))
    assert await LlmUnderstander(model)(message)


@pytest.mark.parametrize(
    ("message", "said"),
    [
        ("maggi hata do", "maggi"),
        ("maggi aur parle-g hata do", "maggi"),
        ("maggi nikaal do", "maggi nikaal do"),
        ("maggi wapas le lo", "maggi"),
    ],
)
@pytest.mark.asyncio
async def test_a_removal_word_in_the_message_keeps_the_remove(message: str, said: str) -> None:
    model = FakeModel(LlmOrder(items=[LlmItem(said=said, action="remove", name="maggi")]))
    [item] = await LlmUnderstander(model)(message, CART)
    assert item.action == "remove"


@pytest.mark.asyncio
async def test_a_question_item_has_no_amount() -> None:
    model = FakeModel(
        LlmOrder(items=[LlmItem(said="biscuit", action="ask", name="Biscuit", quantity=2)])
    )
    assert await LlmUnderstander(model)("biscuit me kya kya hai") == [
        ParsedItem("biscuit", None, None, "ask")
    ]


@pytest.mark.asyncio
async def test_aur_kya_is_part_of_the_question() -> None:
    # "biscuit me aur kya hai" asks what else there is; it never adds more of the cart line
    model = FakeModel(
        LlmOrder(items=[LlmItem(said="BIscuit", action="increase", line=2, name="biscuit")])
    )
    [item] = await LlmUnderstander(model)("BIscuit me aur kya he", CART)
    assert (item.text, item.action) == ("biscuit", "ask")


@pytest.mark.asyncio
async def test_an_order_and_a_question_in_one_message() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(said="2 maggi", name="maggi", quantity=2),
                LlmItem(said="biscuit", name="biscuit"),
            ]
        )
    )
    items = await LlmUnderstander(model)("2 maggi aur biscuit me kya hai")
    assert [(i.text, i.action) for i in items] == [("maggi", "add"), ("biscuit", "ask")]


@pytest.mark.skipif(
    not (llm_configured() and os.environ.get("RUN_LLM_TESTS") == "1"),
    reason="calls the real LLM: set RUN_LLM_TESTS=1 and the provider key",
)
@pytest.mark.parametrize(
    ("message", "expected"),
    [
        ("biscuit me aur kya hai", [("biscuit", "ask")]),
        ("2 maggi aur biscuit me kya kya hai", [("maggi", "add"), ("biscuit", "ask")]),
        ("tel kitne ka hai", [("oil", "ask")]),
        ("kya kya milta hai aapke yahan", []),
    ],
)
@pytest.mark.asyncio
async def test_real_model_reads_questions(message: str, expected: list[tuple[str, str]]) -> None:
    from maneeo_bot.agent.llm_understand import build_understander

    items = await build_understander()(message)
    assert [(i.text, i.action) for i in items] == expected
