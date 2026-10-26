"""Score the order-parsing prompt against tests/agent_eval/cases.py using the real model.

    uv run python -m scripts.eval_agent_parse            # all cases
    uv run python -m scripts.eval_agent_parse -v         # also print passing cases
    uv run python -m scripts.eval_agent_parse -c hinglish typo

Needs the agent LLM provider key (see .env.example). Costs one model call per case.
"""

import argparse
import asyncio
import statistics
import time
from collections import defaultdict
from decimal import Decimal

from src.agent.llm_understand import build_understander, llm_configured
from tests.agent_eval.cases import CASES, Item

_CONCURRENCY = 1  # the provider rate-limits; 4 at once returned HTTP 429
_RETRIES = 5


def _as_items(parsed: list) -> list[Item]:  # type: ignore[type-arg]
    return [(p.text, float(p.quantity) if p.quantity is not None else None, p.unit) for p in parsed]


def _stem(name: str) -> str:
    """Plural vs singular is the matcher's job, not the model's."""
    return name[:-1] if name.endswith("s") and len(name) > 3 else name


def _same(got: list[Item], want: list[Item]) -> bool:
    if len(got) != len(want):
        return False
    return all(
        _stem(g[0]) == _stem(w[0])
        and g[2] == w[2]
        and (g[1] is None) == (w[1] is None)
        and (g[1] is None or Decimal(str(g[1])) == Decimal(str(w[1])))
        for g, w in zip(got, want, strict=True)
    )


async def main() -> int:
    args = argparse.ArgumentParser()
    args.add_argument("-v", "--verbose", action="store_true")
    args.add_argument("-c", "--categories", nargs="*")
    opts = args.parse_args()
    if not llm_configured():
        print("No LLM key configured; set it in backend/.env first.")
        return 2

    cases = [c for c in CASES if not opts.categories or c[0] in opts.categories]
    understand = build_understander(fallback=False)  # never score fallback output as the model's
    gate = asyncio.Semaphore(_CONCURRENCY)

    async def run(case):  # type: ignore[no-untyped-def]
        async with gate:
            for attempt in range(_RETRIES):
                start = time.perf_counter()
                try:
                    return case, _as_items(await understand(case[1])), time.perf_counter() - start
                except Exception as exc:
                    error = f"{type(exc).__name__}: {str(exc)[-120:]}"
                    await asyncio.sleep(2 * (attempt + 1))
            return case, error, 0.0

    results = await asyncio.gather(*(run(c) for c in cases))

    by_category: dict[str, list[bool]] = defaultdict(list)
    latencies = []
    failures = []
    errored = []
    for (category, message, want), got, seconds in results:
        if isinstance(got, str):
            errored.append((category, message, got))
            continue
        ok = _same(got, want)
        by_category[category].append(ok)
        latencies.append(seconds)
        if not ok:
            failures.append((category, message, want, got))
        elif opts.verbose:
            print(f"ok    [{category}] {message!r}")

    for category, message, want, got in failures:
        print(f"FAIL  [{category}] {message!r}\n        want {want}\n        got  {got}")

    for category, message, error in errored:
        print(f"ERROR [{category}] {message!r} (not scored)\n        {error}")

    print("\nBy category:")
    for category, oks in by_category.items():
        print(f"  {category:<11} {sum(oks)}/{len(oks)}")
    total = sum(sum(v) for v in by_category.values())
    print(f"\nPassed {total}/{len(results) - len(errored)} scored ({len(errored)} errored)")
    lat = sorted(latencies) or [0.0]
    print(
        f"Latency  median {statistics.median(lat):.1f}s  "
        f"p90 {lat[int(len(lat) * 0.9) - 1]:.1f}s  max {lat[-1]:.1f}s"
    )
    return 0 if not failures and not errored else 1


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
