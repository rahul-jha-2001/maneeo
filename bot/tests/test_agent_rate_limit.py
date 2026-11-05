import asyncio
import time
from decimal import Decimal
from typing import Any

import pytest

from maneeo_bot.agent.llm_understand import LlmOrder, LlmUnderstander
from maneeo_bot.agent.parser import ParsedItem
from maneeo_bot.agent.rate_limit import AsyncRateLimiter, RateLimited


async def _use(limiter: AsyncRateLimiter) -> float:
    start = time.monotonic()
    async with limiter.slot():
        pass
    return time.monotonic() - start


@pytest.mark.asyncio
async def test_calls_under_the_limit_do_not_wait() -> None:
    limiter = AsyncRateLimiter(max_requests=3, per_seconds=1.0, max_concurrent=3, max_wait=1.0)
    waits = [await _use(limiter) for _ in range(3)]
    assert max(waits) < 0.05


@pytest.mark.asyncio
async def test_call_over_the_limit_waits_for_the_window() -> None:
    limiter = AsyncRateLimiter(max_requests=2, per_seconds=0.3, max_concurrent=5, max_wait=2.0)
    await _use(limiter)
    await _use(limiter)
    assert await _use(limiter) >= 0.25


@pytest.mark.asyncio
async def test_waiting_longer_than_max_wait_raises() -> None:
    limiter = AsyncRateLimiter(max_requests=1, per_seconds=5.0, max_concurrent=5, max_wait=0.1)
    await _use(limiter)
    with pytest.raises(RateLimited):
        await _use(limiter)


@pytest.mark.asyncio
async def test_concurrency_is_capped() -> None:
    limiter = AsyncRateLimiter(max_requests=100, per_seconds=1.0, max_concurrent=2, max_wait=2.0)
    running = peak = 0

    async def job() -> None:
        nonlocal running, peak
        async with limiter.slot():
            running += 1
            peak = max(peak, running)
            await asyncio.sleep(0.05)
            running -= 1

    await asyncio.gather(*(job() for _ in range(6)))
    assert peak == 2


@pytest.mark.asyncio
async def test_slot_is_released_when_the_body_fails() -> None:
    limiter = AsyncRateLimiter(max_requests=100, per_seconds=1.0, max_concurrent=1, max_wait=0.2)
    with pytest.raises(ValueError):
        async with limiter.slot():
            raise ValueError
    assert await _use(limiter) < 0.05


class _Model:
    def __init__(self) -> None:
        self.calls = 0

    async def ainvoke(self, input: Any, /) -> LlmOrder:
        self.calls += 1
        return LlmOrder(items=[])


@pytest.mark.asyncio
async def test_understander_falls_back_without_calling_the_model_when_rate_limited() -> None:
    limiter = AsyncRateLimiter(max_requests=1, per_seconds=5.0, max_concurrent=1, max_wait=0.05)
    model = _Model()
    understand = LlmUnderstander(model, limiter=limiter)
    await understand("hi")  # uses the only slot
    items = await understand("2 kg rice")
    assert model.calls == 1
    assert items == [ParsedItem("rice", Decimal(2), "kg")]


@pytest.mark.asyncio
async def test_strict_understander_surfaces_rate_limiting() -> None:
    limiter = AsyncRateLimiter(max_requests=1, per_seconds=5.0, max_concurrent=1, max_wait=0.05)
    understand = LlmUnderstander(_Model(), limiter=limiter, fallback=False)
    await understand("hi")
    with pytest.raises(RateLimited):
        await understand("again")
