import asyncio
import json
from typing import Any, Literal, Protocol

from pydantic import BaseModel, Field

from src.agent.grounding import ground, tokens
from src.agent.parser import ParsedItem, parse_order_text
from src.agent.pasted import without_pasted_data
from src.agent.prompts import ORDER_PARSE_SYSTEM
from src.agent.rate_limit import AsyncRateLimiter
from src.shared.config import get_settings
from src.shared.observability.logging import get_logger

events = get_logger(__name__)


Action = Literal["add", "set", "increase", "decrease", "remove"]

# Words that mean the message changes what is already in the cart. When the model fails on
# such a message, the plain parser (adds only) would do the wrong thing, so nothing changes.
_CHANGE_WORDS = {
    "hata", "hatao", "hatado", "kam", "remove", "delete", "cancel", "set", "karo", "kardo",
    "nahi", "mat", "हटा", "हटाओ", "कम", "नहीं",
}  # fmt: skip


class NotUnderstood(Exception):
    """The model failed on a message that changes the cart; the cart must stay as it is."""


_PLACEHOLDERS = {"unknown", "item", "items", "product", "none", "n/a", "na", "null"}


def _clean(items: list[ParsedItem]) -> list[ParsedItem]:
    """Drop the model's known slips: placeholder names and repeated entries."""
    items = [i for i in items if i.text not in _PLACEHOLDERS]
    detailed = {(i.text, i.action) for i in items if i.quantity is not None or i.unit is not None}
    seen: set[ParsedItem] = set()
    kept: list[ParsedItem] = []
    for item in items:
        bare = item.quantity is None and item.unit is None
        if item in seen or (bare and (item.text, item.action) in detailed):
            continue
        seen.add(item)
        kept.append(item)
    return kept


class LlmItem(BaseModel):
    said: str  # the customer's own words for this item, checked against the message
    action: Action = "add"
    line: int | None = None
    name: str
    quantity: float | None = None
    unit: Literal["kg", "g", "l", "ml", "pc"] | None = None


class LlmOrder(BaseModel):
    items: list[LlmItem] = Field(default_factory=list)


class StructuredModel(Protocol):
    async def ainvoke(self, input: Any, /) -> Any: ...


class LlmUnderstander:
    """Turns a customer message into order items, falling back to the plain parser."""

    def __init__(
        self,
        model: StructuredModel,
        timeout_seconds: float = 10.0,
        fallback: bool = True,
        limiter: AsyncRateLimiter | None = None,
    ) -> None:
        self._model = model
        self._timeout = timeout_seconds
        self._fallback = fallback  # False lets errors surface, for evaluation
        self._limiter = limiter

    async def _invoke(self, text: str, cart: list[dict[str, object]]) -> Any:
        payload = json.dumps({"cart": cart, "message": text}, ensure_ascii=False)
        messages = [("system", ORDER_PARSE_SYSTEM), ("human", payload)]
        return await asyncio.wait_for(self._model.ainvoke(messages), self._timeout)

    async def __call__(
        self, text: str, cart: list[dict[str, object]] | None = None
    ) -> list[ParsedItem]:
        text = without_pasted_data(text)  # pasted JSON is never an order
        if not tokens(text):
            return []
        try:
            if self._limiter is None:
                raw_order = await self._invoke(text, cart or [])
            else:
                async with self._limiter.slot():
                    raw_order = await self._invoke(text, cart or [])
            order = LlmOrder.model_validate(raw_order)
        except Exception as exc:  # network, timeout, bad output: never block the customer
            if not self._fallback:
                raise
            events.warning(
                "agent.llm_understand_failed", error=type(exc).__name__, detail=str(exc)[-200:]
            )
            if set(tokens(text)) & _CHANGE_WORDS:
                raise NotUnderstood(text) from exc
            return parse_order_text(text)
        items: list[ParsedItem] = []
        seen_words: set[tuple[str, ...]] = set()
        for raw in order.items:
            name = raw.name.strip().lower()
            words = tuple(tokens(raw.said))
            trusted = ground(text, raw.said, raw.quantity, raw.unit) if name else None
            if trusted is None or words in seen_words:
                events.info("agent.llm_item_rejected", said=raw.said, name=raw.name)
                continue
            seen_words.add(words)
            quantity, unit = (None, None) if raw.action == "remove" else trusted
            items.append(ParsedItem(name, quantity, unit, raw.action, raw.line))
        return _clean(items)


def _build_chat_model() -> Any:
    settings = get_settings()
    model = settings.AGENT_PARSE_MODEL
    if settings.AGENT_LLM_PROVIDER == "sarvam":
        from langchain_sarvam import ChatSarvam

        if settings.SARVAM_API_KEY is None:
            raise RuntimeError("SARVAM_API_KEY is not set")
        return ChatSarvam(
            model=model or "sarvam-105b-conversations",
            max_tokens=512,
            temperature=0,
            api_key=settings.SARVAM_API_KEY,
            max_retries=1,
        )
    from langchain_anthropic import ChatAnthropic

    if settings.ANTHROPIC_API_KEY is None:
        raise RuntimeError("ANTHROPIC_API_KEY is not set")
    return ChatAnthropic(  # type: ignore[call-arg]  # "stop" is optional at runtime
        model_name=model or "claude-haiku-5-5",
        api_key=settings.ANTHROPIC_API_KEY,
        max_retries=1,
    )


def llm_configured() -> bool:
    settings = get_settings()
    key = (
        settings.SARVAM_API_KEY
        if settings.AGENT_LLM_PROVIDER == "sarvam"
        else settings.ANTHROPIC_API_KEY
    )
    return key is not None


_limiter: AsyncRateLimiter | None = None


def _shared_limiter() -> AsyncRateLimiter:
    """One limiter per process, so every conversation draws on the same quota."""
    global _limiter
    if _limiter is None:
        settings = get_settings()
        _limiter = AsyncRateLimiter(
            max_requests=settings.AGENT_LLM_REQUESTS_PER_MINUTE,
            per_seconds=60.0,
            max_concurrent=settings.AGENT_LLM_MAX_CONCURRENT,
            max_wait=settings.AGENT_LLM_MAX_QUEUE_WAIT_SECONDS,
        )
    return _limiter


def build_understander(fallback: bool = True, rate_limited: bool = True) -> LlmUnderstander:
    chat = _build_chat_model()
    return LlmUnderstander(
        chat.with_structured_output(LlmOrder),
        get_settings().AGENT_LLM_TIMEOUT_SECONDS,
        fallback=fallback,
        limiter=_shared_limiter() if rate_limited else None,
    )
