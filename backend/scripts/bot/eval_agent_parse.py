"""Score the order-parsing prompt against tests/bot/agent_eval/cases.py using the real model.

    uv run python -m scripts.bot.eval_agent_parse              # the original 54 cases, once
    uv run python -m scripts.bot.eval_agent_parse --set gold   # the 304-case gold set
    uv run python -m scripts.bot.eval_agent_parse --set cart   # cart-context cases (actions, lines)
    uv run python -m scripts.bot.eval_agent_parse --runs 3     # shows flaky cases
    uv run python -m scripts.bot.eval_agent_parse -c hinglish typo -v

Measures the model alone: no fallback parser and no production rate limiter, so a score
never hides an API error. Needs the agent LLM provider key (see .env.example) and costs
one model call per case per run.
"""

import argparse
import asyncio
import statistics
import time
from collections import defaultdict
from collections.abc import Sequence
from decimal import Decimal

from src.bot.agent.llm_understand import LlmUnderstander, build_understander, llm_configured
from tests.bot.agent_eval.cart_cases import CART_CASES
from tests.bot.agent_eval.cases import CASES, Item
from tests.bot.agent_eval.gold_cases import GOLD

_RETRIES = 5  # the provider answers HTTP 429 when called too fast


def _as_items(parsed: list) -> list[Item]:  # type: ignore[type-arg]
    """The parsed cart changes; questions ("ask") are not labelled in the gold sets."""
    return [
        (p.text, float(p.quantity) if p.quantity is not None else None, p.unit, p.action, p.line)
        for p in parsed
        if p.action != "ask"
    ]


# Names that find the same catalogue product. Scoring a naming choice as a parse failure
# would hide real mistakes; quantities and units are still compared exactly.
_SAME_PRODUCT = {
    "chawal": "rice",
    "doodh": "milk",
    "dudh": "milk",
    "tel": "oil",
    "namak": "salt",
    "cheeni": "sugar",
    "chini": "sugar",
    "atta": "flour",
    "aata": "flour",
    "wheat flour": "flour",
    "gehu": "wheat",
    "gehun": "wheat",
    "pyaaz": "onion",
    "pyaj": "onion",
    "aloo": "potato",
    "tamatar": "tomato",
    "dahi": "curd",
    "yogurt": "curd",
    "makhan": "butter",
    "anda": "eggs",
    "ande": "eggs",
    "egg": "eggs",
    "sooji": "semolina",
    "suji": "semolina",
    "rava": "semolina",
    "haldi": "turmeric",
    "lal mirch": "chilli powder",
    "red chilli": "chilli powder",
    "red chilli powder": "chilli powder",
    "chilli powder": "chilli powder",  # keeps "chilli" below from doubling it
    "chilli": "chilli powder",
    "machis": "matchbox",
    "matches": "matchbox",
    "sabun": "soap",
    "chai patti": "tea",
    "tea leaves": "tea",
    "kela": "bananas",
    "kele": "bananas",
    "banana": "bananas",
    "biscuits": "biscuit",
}


def _singular(word: str) -> str:
    if word == "eggs" or len(word) <= 3:
        return word
    if word.endswith("oes"):
        return word[:-2]  # tomatoes, potatoes
    return word[:-1] if word.endswith("s") else word


def _canonical(name: str) -> str:
    """Map a name to one spelling per product, phrase by phrase ("amul doodh" -> "amul milk")."""
    words = name.lower().replace("-", " - ").split()
    out: list[str] = []
    i = 0
    while i < len(words):
        two = " ".join(words[i : i + 2])
        if i + 1 < len(words) and two in _SAME_PRODUCT:
            out.append(_SAME_PRODUCT[two])
            i += 2
            continue
        word = words[i]
        word = _SAME_PRODUCT.get(word, word)
        out.append(_singular(word))
        i += 1
    return " ".join(out).replace(" - ", "-")


Key = tuple[str, str, str | None, str, int | None]


def _key(item: Item) -> Key:
    name, quantity, unit = item[0], item[1], item[2]
    action, line = (item[3], item[4]) if len(item) == 5 else ("add", None)
    q = "" if quantity is None else str(Decimal(str(quantity)).normalize())
    return _canonical(name), q, unit, action, line


def _name_fits(got_name: str, want_name: str) -> bool:
    """Equal, or more specific by trailing words: "fortune" -> "fortune oil" still finds the
    product. An added leading word ("milk" -> "amul milk") is an invented brand and fails."""
    got_words, want_words = got_name.split(), want_name.split()
    return got_words[: len(want_words)] == want_words


def _same(got: Sequence[Item], want: Sequence[Item]) -> bool:
    """Same items, in any order: the parser may list them differently from the label.

    A change aimed at a cart line is judged by the line, not the product name: the line
    is what the cart code acts on, and "maggi" or "maggi noodles" both mean line 2."""
    if len(got) != len(want):
        return False
    got_left: list[Key | None] = [_key(g) for g in got]
    want_left: list[Key | None] = [_key(w) for w in want]
    # exact names first, so a more-specific match never steals another item's exact match
    for exact in (True, False):
        for wi, w in enumerate(want_left):
            if w is None:
                continue
            for gi, g in enumerate(got_left):
                if g is None or g[1:] != w[1:]:
                    continue
                by_line = w[3] != "add" and w[4] is not None
                if by_line or g[0] == w[0] or (not exact and _name_fits(g[0], w[0])):
                    got_left[gi] = want_left[wi] = None
                    break
    return all(w is None for w in want_left)


async def _run_case(
    understand: LlmUnderstander, message: str, cart: list[dict[str, object]]
) -> tuple[list[Item] | str, float]:
    error = ""
    for attempt in range(_RETRIES):
        start = time.perf_counter()
        try:
            return _as_items(await understand(message, cart)), time.perf_counter() - start
        except Exception as exc:
            error = f"{type(exc).__name__}: {str(exc)[-120:]}"
            await asyncio.sleep(2 * (attempt + 1))
    return error, 0.0


async def main() -> int:
    args = argparse.ArgumentParser()
    args.add_argument("-v", "--verbose", action="store_true", help="print passing cases too")
    args.add_argument("-c", "--categories", nargs="*")
    args.add_argument("--runs", type=int, default=1, help="repeat every case N times")
    args.add_argument(
        "--set",
        choices=("basic", "gold", "all", "cart"),
        default="basic",
        help="basic: the original 54; gold: the reviewed 304; all: both; cart: with a cart",
    )
    opts = args.parse_args()
    if not llm_configured():
        print("No LLM key configured; set it in backend/.env first.")
        return 2

    selected = {"basic": CASES, "gold": GOLD, "all": CASES + GOLD, "cart": []}
    flat: list[tuple[str, str, list[Item], list[dict[str, object]]]] = [
        (c, m, w, []) for c, m, w in selected[opts.set]
    ]
    if opts.set == "cart":
        flat = [(c, m, w, cart) for c, cart, m, w in CART_CASES]
    cases = [c for c in flat if not opts.categories or c[0] in opts.categories]
    understand = build_understander(fallback=False, rate_limited=False)

    # keyed by case number: the same message can appear with different carts
    passes: dict[int, int] = defaultdict(int)
    wrong: dict[int, list[list[Item]]] = defaultdict(list)
    errors: dict[int, list[str]] = defaultdict(list)
    latencies: list[float] = []
    run_scores: list[int] = []
    for _ in range(opts.runs):
        score = 0
        for i, (_category, message, want, cart) in enumerate(cases):  # one at a time: rate limits
            got, seconds = await _run_case(understand, message, cart)
            if isinstance(got, str):
                errors[i].append(got)
                continue
            latencies.append(seconds)
            if _same(got, want):
                passes[i] += 1
                score += 1
            else:
                wrong[i].append(got)
        run_scores.append(score)

    by_category: dict[str, list[int]] = defaultdict(list)
    for i, (category, message, want, _cart) in enumerate(cases):
        ok = passes[i]
        by_category[category].append(ok)
        if ok == opts.runs and not opts.verbose:
            continue
        label = "ok   " if ok == opts.runs else ("FLAKY" if ok else "FAIL ")
        print(f"{label} {ok}/{opts.runs} [{category}] {message!r}")
        if ok < opts.runs:
            print(f"        want {want}")
            for got in {repr(g): g for g in wrong[i]}.values():
                print(f"        got  {got}")
            for error in set(errors[i]):
                print(f"        error {error}")

    print("\nBy category (cases passing every run / cases):")
    for category, oks in by_category.items():
        print(f"  {category:<12} {sum(o == opts.runs for o in oks)}/{len(oks)}")
    stable = sum(passes[i] == opts.runs for i in range(len(cases)))
    print(f"\nPassed every run: {stable}/{len(cases)}")
    print(f"Per-run scores:   {run_scores} of {len(cases)}")
    print(f"Errored calls:    {sum(len(e) for e in errors.values())}")
    if latencies:
        lat = sorted(latencies)
        print(
            f"Latency          median {statistics.median(lat):.1f}s  "
            f"p90 {lat[max(int(len(lat) * 0.9) - 1, 0)]:.1f}s  max {lat[-1]:.1f}s"
        )
    return 0 if stable == len(cases) and not errors else 1


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
