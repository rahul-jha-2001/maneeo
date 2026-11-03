"""Score the order-parsing prompt against tests/agent_eval/cases.py using the real model.

    uv run python -m scripts.eval_agent_parse              # the original 54 cases, once
    uv run python -m scripts.eval_agent_parse --set gold   # the 304-case gold set
    uv run python -m scripts.eval_agent_parse --runs 3     # every case 3 times: shows flaky cases
    uv run python -m scripts.eval_agent_parse -c hinglish typo -v

Measures the model alone: no fallback parser and no production rate limiter, so a score
never hides an API error. Needs the agent LLM provider key (see .env.example) and costs
one model call per case per run.
"""

import argparse
import asyncio
import statistics
import time
from collections import defaultdict
from decimal import Decimal

from src.agent.llm_understand import LlmUnderstander, build_understander, llm_configured
from tests.agent_eval.cases import CASES, Case, Item
from tests.agent_eval.gold_cases import GOLD

_RETRIES = 5  # the provider answers HTTP 429 when called too fast


def _as_items(parsed: list) -> list[Item]:  # type: ignore[type-arg]
    return [(p.text, float(p.quantity) if p.quantity is not None else None, p.unit) for p in parsed]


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


def _key(item: Item) -> tuple[str, str, str | None]:
    name, quantity, unit = item
    q = "" if quantity is None else str(Decimal(str(quantity)).normalize())
    return _canonical(name), q, unit


def _name_fits(got_name: str, want_name: str) -> bool:
    """Equal, or more specific by trailing words: "fortune" -> "fortune oil" still finds the
    product. An added leading word ("milk" -> "amul milk") is an invented brand and fails."""
    got_words, want_words = got_name.split(), want_name.split()
    return got_words[: len(want_words)] == want_words


def _same(got: list[Item], want: list[Item]) -> bool:
    """Same items, in any order: the parser may list them differently from the label."""
    if len(got) != len(want):
        return False
    got_left: list[tuple[str, str, str | None] | None] = [_key(g) for g in got]
    want_left: list[tuple[str, str, str | None] | None] = [_key(w) for w in want]
    # exact names first, so a more-specific match never steals another item's exact match
    for exact in (True, False):
        for wi, w in enumerate(want_left):
            if w is None:
                continue
            for gi, g in enumerate(got_left):
                if g is None or g[1:] != w[1:]:
                    continue
                if g[0] == w[0] or (not exact and _name_fits(g[0], w[0])):
                    got_left[gi] = want_left[wi] = None
                    break
    return all(w is None for w in want_left)


async def _run_case(understand: LlmUnderstander, message: str) -> tuple[list[Item] | str, float]:
    error = ""
    for attempt in range(_RETRIES):
        start = time.perf_counter()
        try:
            return _as_items(await understand(message, [])), time.perf_counter() - start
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
        choices=("basic", "gold", "all"),
        default="basic",
        help="basic: the original 54; gold: the reviewed 304; all: both",
    )
    opts = args.parse_args()
    if not llm_configured():
        print("No LLM key configured; set it in backend/.env first.")
        return 2

    pool = {"basic": CASES, "gold": GOLD, "all": CASES + GOLD}[opts.set]
    cases: list[Case] = [c for c in pool if not opts.categories or c[0] in opts.categories]
    understand = build_understander(fallback=False, rate_limited=False)

    passes: dict[str, int] = defaultdict(int)
    wrong: dict[str, list[list[Item]]] = defaultdict(list)
    errors: dict[str, list[str]] = defaultdict(list)
    latencies: list[float] = []
    run_scores: list[int] = []
    for _ in range(opts.runs):
        score = 0
        for _category, message, want in cases:  # one at a time: the provider rate-limits
            got, seconds = await _run_case(understand, message)
            if isinstance(got, str):
                errors[message].append(got)
                continue
            latencies.append(seconds)
            if _same(got, want):
                passes[message] += 1
                score += 1
            else:
                wrong[message].append(got)
        run_scores.append(score)

    by_category: dict[str, list[int]] = defaultdict(list)
    for category, message, want in cases:
        ok = passes[message]
        by_category[category].append(ok)
        if ok == opts.runs and not opts.verbose:
            continue
        label = "ok   " if ok == opts.runs else ("FLAKY" if ok else "FAIL ")
        print(f"{label} {ok}/{opts.runs} [{category}] {message!r}")
        if ok < opts.runs:
            print(f"        want {want}")
            for got in {repr(g): g for g in wrong[message]}.values():
                print(f"        got  {got}")
            for error in set(errors[message]):
                print(f"        error {error}")

    print("\nBy category (cases passing every run / cases):")
    for category, oks in by_category.items():
        print(f"  {category:<12} {sum(o == opts.runs for o in oks)}/{len(oks)}")
    stable = sum(passes[m] == opts.runs for _, m, _ in cases)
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
