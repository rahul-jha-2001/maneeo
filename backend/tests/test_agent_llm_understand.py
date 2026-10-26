import asyncio
from decimal import Decimal
from typing import Any

import pytest

from src.agent.llm_understand import LlmItem, LlmOrder, LlmUnderstander, llm_configured
from src.agent.parser import ParsedItem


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
                LlmItem(name="Rice", quantity=0.5, unit="kg"),
                LlmItem(name="Parle-G", quantity=3, unit=None),
                LlmItem(name="Salt", quantity=None, unit=None),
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
                LlmItem(name="  ", quantity=1, unit=None),
                LlmItem(name="oil", quantity=-2, unit=None),
                LlmItem(name="sugar", quantity=0, unit="kg"),
            ]
        )
    )
    items = await LlmUnderstander(model)("whatever")
    assert items == [ParsedItem("oil", None, None), ParsedItem("sugar", None, "kg")]


@pytest.mark.asyncio
async def test_empty_model_answer_means_nothing_understood() -> None:
    assert await LlmUnderstander(FakeModel(LlmOrder(items=[])))("how are you") == []


@pytest.mark.skipif(not llm_configured(), reason="needs the agent LLM provider key")
@pytest.mark.parametrize(
    ("message", "expected"),
    [
        ("aadha kilo chawal aur ek litre tel", [("rice", "0.5", "kg"), ("oil", "1", "l")]),
        ("2 parle-g and 1 tata salt", [("parle-g", "2", None), ("tata salt", "1", None)]),
        ("bhaiya 3 packet maggi bhej do", [("maggi", "3", "pc")]),
        ("good morning", []),
    ],
)
@pytest.mark.asyncio
async def test_real_model_reads_messy_messages(
    message: str, expected: list[tuple[str, str | None, str | None]]
) -> None:
    from src.agent.llm_understand import build_understander

    items = await build_understander()(message)
    got = [(i.text, str(i.quantity) if i.quantity is not None else None, i.unit) for i in items]
    assert got == [(n, q, u) for n, q, u in expected]


@pytest.mark.asyncio
async def test_placeholder_names_are_dropped() -> None:
    model = FakeModel(
        LlmOrder(items=[LlmItem(name="unknown"), LlmItem(name="Item"), LlmItem(name="n/a")])
    )
    assert await LlmUnderstander(model)("👍") == []


@pytest.mark.asyncio
async def test_exact_duplicates_are_collapsed() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(name="salt", quantity=1, unit="pc"),
                LlmItem(name="salt", quantity=1, unit="pc"),
            ]
        )
    )
    assert await LlmUnderstander(model)("ek packet namak") == [ParsedItem("salt", Decimal(1), "pc")]


@pytest.mark.asyncio
async def test_a_bare_repeat_of_a_detailed_item_is_dropped() -> None:
    model = FakeModel(
        LlmOrder(
            items=[
                LlmItem(name="salt", quantity=1, unit="pc"),
                LlmItem(name="salt"),
                LlmItem(name="rice"),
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
                LlmItem(name="milk", quantity=1, unit="l"),
                LlmItem(name="milk", quantity=500, unit="ml"),
            ]
        )
    )
    assert len(await LlmUnderstander(model)("1 litre milk and 500 ml milk")) == 2
