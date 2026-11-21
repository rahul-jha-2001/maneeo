import asyncio
import json
import logging
import re
from typing import Any, Literal, Protocol

from pydantic import BaseModel, Field

from src.bot.agent.catalog_view import ProductView
from src.bot.agent.grounding import ground, names_size, tokens
from src.bot.agent.parser import ParsedItem, parse_order_text
from src.bot.agent.pasted import without_pasted_data
from src.bot.agent.prompts import ORDER_PARSE_SYSTEM
from src.bot.agent.rate_limit import AsyncRateLimiter
from src.shared.config import get_settings

logger = logging.getLogger(__name__)


# ask: the customer asks what the shop has or what it costs ("biscuit me kya kya hai").
Action = Literal["add", "set", "increase", "decrease", "remove", "ask"]

# A remove must say so in the customer's own words. Without one, the model has turned a
# mention ("tamatar kitne ka hai", "delivery kab tak") into a remove.
_REMOVE_WORDS = {
    "hata", "hatao", "hatado", "hatana", "nikal", "nikalo", "nikaldo", "nikaal", "nikaalo",
    "nikaaldo", "remove", "delete", "cancel", "mat", "nahi", "nai", "nahin", "na", "no",
    "without", "rehne", "bina", "wapas", "vapas",
    "हटा", "हटाओ", "हटाना", "निकाल", "निकालो", "नहीं", "मत", "बिना", "वापस",
}  # fmt: skip

# Words that mean the message changes what is already in the cart. When the model fails on
# such a message, the plain parser (adds only) would do the wrong thing, so nothing changes.
_CHANGE_WORDS = _REMOVE_WORDS | {
    "kam", "set", "kar", "karo", "kardo", "ghata", "ghatao", "ghatado", "badha", "badhao",
    "badhado", "कम", "कर", "करो", "घटा", "घटाओ", "बढ़ा", "बढ़ाओ",
}  # fmt: skip


# Names the model sometimes lists that are never products.
_NOT_PRODUCTS = {
    "delivery", "bill", "payment", "price", "prices", "rate", "order", "namaste", "hello",
    "hi", "typo", "discount", "cash", "upi", "prompt", "time", "paise", "money",
}  # fmt: skip

# A clause that asks a price / availability / status question and has no order word is
# a mention, not an order: "aur tamatar kitne ka hai?", "batao ghee ka rate".
_QUESTION_WORDS = {
    "kitne", "kitna", "kitni", "rate", "daam", "dam", "price", "bhav", "kya", "kab",
    "milega", "milegi", "milenge", "milta", "milte", "kaun", "kaunsa", "kaunse", "konsa",
    "konse", "kon", "कितने", "कितना", "कितनी", "रेट", "दाम", "क्या", "कब", "मिलता", "कौन",
    "कौनसा",
}  # fmt: skip
_ORDER_WORDS = {
    "bhej", "bhejo", "bhejna", "bhejdo", "bhejiye", "chahiye", "chaiye", "de", "dena", "dedo",
    "dijiye", "la", "lana", "laana", "lao", "le", "lena", "aana", "send", "add", "daal",
    "daalo", "rakh", "rakho", "bhijwa", "भेज", "भेजो", "भेजना", "चाहिए", "दे", "देना",
    "ला", "लाना", "लाओ", "ले",  # not "दो": it also means "two"
}  # fmt: skip
_SENTENCE_BREAK = re.compile(r"[,?.!;\n]")
# "aur kya" / "aur kaun" ("biscuit me aur kya hai") asks what else there is: not a break.
_CLAUSE_BREAK = re.compile(
    r"[,?.!;\n]|\s+(?:aur|and|और|phir|fir)\s+(?!(?:kya|kaun|kaunsa|konsa|kon|क्या|कौन)\b)",
    re.IGNORECASE,
)


def _in_question_clause(message: str, said: str, has_amount: bool) -> bool:
    """The item's own clause asks a question and does not order anything.

    An item with an amount that a later clause orders is kept: in "2 kg chawal kitne ka
    padega, bhej do" the "bhej do" is for the chawal."""
    said_words = set(tokens(said))
    clauses = [set(tokens(clause)) for clause in _CLAUSE_BREAK.split(message)]
    for i, words in enumerate(clauses):
        if said_words and said_words <= words:
            if not words & _QUESTION_WORDS or words & _ORDER_WORDS:
                return False
            ordered_later = any(later & _ORDER_WORDS for later in clauses[i + 1 :])
            return not (has_amount and ordered_later)
    return False


def is_question(message: str) -> bool:
    """The message asks something ("kya kya milta hai") rather than ordering."""
    words = set(tokens(message))
    return bool(words & _QUESTION_WORDS) and not words & _ORDER_WORDS


def _says_remove(message: str, said: str) -> bool:
    """A removal word in the item's own sentence ("maggi aur parle-g hata do")."""
    said_words = set(tokens(said))
    for sentence in _SENTENCE_BREAK.split(message):
        words = set(tokens(sentence))
        if said_words and said_words <= words:
            return bool(words & _REMOVE_WORDS)
    return bool(said_words & _REMOVE_WORDS)


class NotUnderstood(Exception):
    """The model failed on a message that changes the cart; the cart must stay as it is."""


_PLACEHOLDERS = {
    "unknown", "item", "items", "product", "products", "none", "n/a", "na", "null",
    # an open question ("kya kya milta hai") names nothing in particular
    "general", "anything", "everything", "all", "sab", "sab kuch", "sabkuch", "kuch",
    "saman", "samaan", "cheez", "cheezein", "stock",
}  # fmt: skip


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
    unit: Literal["kg", "g", "l", "ml", "pc", "rs"] | None = None
    # With a catalogue: its short ids ("p3", "p3o2"); checked and mapped back by code.
    product: str | None = None
    size: str | None = None
    matches: list[str] = Field(default_factory=list)


class _Catalogue:
    """The store's catalogue as the model sees it, with short ids it can copy reliably."""

    def __init__(self, products: list[ProductView]) -> None:
        self.payload: list[dict[str, Any]] = []
        self.products: dict[str, str] = {}  # "p3" -> product id
        self.sizes: dict[str, tuple[str, str, str, str]] = {}  # "p3o2" -> (p, id, label, name)
        for n, product in enumerate(products, start=1):
            short = f"p{n}"
            self.products[short] = str(product.id)
            entry: dict[str, Any] = {"id": short, "name": product.name}
            if len(product.options) > 1:
                entry["sizes"] = []
                for m, option in enumerate(product.options, start=1):
                    size = f"{short}o{m}"
                    self.sizes[size] = (short, str(option.id), option.label, product.name)
                    entry["sizes"].append({"id": size, "label": option.label})
            self.payload.append(entry)

    def ids(self, raw: "LlmItem") -> tuple[str | None, str | None, tuple[str, ...]]:
        """(product id, option id, matching product ids); anything unknown is dropped, and a
        size is kept only when the customer's own words name it."""
        product = self.products.get(raw.product or "")
        size = self.sizes.get(raw.size or "")
        option = (
            size[1]
            if size
            and product
            and size[0] == raw.product
            and names_size(raw.said, size[2], size[3])
            else None
        )
        matches = tuple(dict.fromkeys(self.products[m] for m in raw.matches if m in self.products))
        return product, option, matches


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

    async def _invoke(
        self, text: str, cart: list[dict[str, object]], catalogue: "_Catalogue | None"
    ) -> Any:
        body: dict[str, Any] = {"cart": cart}
        if catalogue is not None:
            body["catalogue"] = catalogue.payload
        body["message"] = text
        payload = json.dumps(body, ensure_ascii=False)
        messages = [("system", ORDER_PARSE_SYSTEM), ("human", payload)]
        return await asyncio.wait_for(self._model.ainvoke(messages), self._timeout)

    async def __call__(
        self,
        text: str,
        cart: list[dict[str, object]] | None = None,
        catalogue: list[ProductView] | None = None,
        trace: dict[str, Any] | None = None,
    ) -> list[ParsedItem]:
        """Read one message. ``catalogue`` grounds the model in the store's products;
        ``trace`` (when given) records the call: source, the model's raw items, errors."""
        trace = trace if trace is not None else {}
        text = without_pasted_data(text)  # pasted JSON is never an order
        if not tokens(text):
            trace["source"] = "empty"
            return []
        shop = _Catalogue(catalogue) if catalogue else None
        try:
            if self._limiter is None:
                raw_order = await self._invoke(text, cart or [], shop)
            else:
                async with self._limiter.slot():
                    raw_order = await self._invoke(text, cart or [], shop)
            order = LlmOrder.model_validate(raw_order)
        except Exception as exc:  # network, timeout, bad output: never block the customer
            trace["source"] = "fallback"
            trace["error"] = type(exc).__name__
            if not self._fallback:
                raise
            logger.warning(
                "agent.llm_understand_failed error=%s detail=%s",
                type(exc).__name__,
                str(exc)[-200:],
            )
            if set(tokens(text)) & _CHANGE_WORDS:
                raise NotUnderstood(text) from exc
            return parse_order_text(text)
        trace["source"] = "llm"
        trace["raw"] = [raw.model_dump() for raw in order.items]
        items: list[ParsedItem] = []
        seen_words: set[tuple[str, ...]] = set()
        for raw in order.items:
            product_id, option_id, matches = shop.ids(raw) if shop else (None, None, ())
            name = raw.name.strip().lower()
            words = tuple(tokens(raw.said))
            trusted = ground(text, raw.said, raw.quantity, raw.unit, name=name) if name else None
            if trusted is None or words in seen_words:
                logger.info("agent.llm_item_rejected said=%s name=%s", raw.said, raw.name)
                continue
            if name in _NOT_PRODUCTS:
                logger.info("agent.llm_item_rejected said=%s name=%s", raw.said, raw.name)
                continue
            removes = raw.action == "remove" and _says_remove(text, raw.said)
            asks = raw.action == "ask" or _in_question_clause(
                text, raw.said, trusted[0] is not None
            )
            if asks and not removes:
                # a price or availability question: answer it, never change the cart
                seen_words.add(words)
                items.append(ParsedItem(name, None, None, "ask", matches=matches))
                continue
            if raw.action == "remove" and not removes:
                logger.info("agent.llm_remove_rejected said=%s name=%s", raw.said, raw.name)
                continue
            seen_words.add(words)
            action, line = raw.action, raw.line
            if not cart and action in ("set", "increase"):
                action, line = "add", None  # nothing to change yet: it can only be an add
            quantity, unit = (None, None) if action == "remove" else trusted
            items.append(ParsedItem(name, quantity, unit, action, line, product_id, option_id))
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
    return key is not None and bool(key.get_secret_value().strip())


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
