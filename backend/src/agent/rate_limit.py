import asyncio
import time
from collections import deque
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager


class RateLimited(Exception):
    """The call would have to wait longer than the caller is willing to."""


class AsyncRateLimiter:
    """Sliding-window request cap plus a concurrency cap, for one process.

    ``slot()`` waits for room, but never longer than ``max_wait`` seconds in total:
    a customer is better served by a fast fallback than by a long silence.
    With several worker processes the real ceiling is ``max_requests`` per worker.
    """

    def __init__(
        self, max_requests: int, per_seconds: float, max_concurrent: int, max_wait: float
    ) -> None:
        self._max_requests = max_requests
        self._window = per_seconds
        self._max_wait = max_wait
        self._sem = asyncio.Semaphore(max_concurrent)
        self._starts: deque[float] = deque()
        self._lock = asyncio.Lock()

    @asynccontextmanager
    async def slot(self) -> AsyncIterator[None]:
        deadline = time.monotonic() + self._max_wait
        try:
            await asyncio.wait_for(self._sem.acquire(), self._max_wait)
        except TimeoutError:
            raise RateLimited("too many calls in flight") from None
        try:
            await self._wait_for_window(deadline)
            yield
        finally:
            self._sem.release()

    async def _wait_for_window(self, deadline: float) -> None:
        while True:
            async with self._lock:
                now = time.monotonic()
                while self._starts and now - self._starts[0] >= self._window:
                    self._starts.popleft()
                if len(self._starts) < self._max_requests:
                    self._starts.append(now)
                    return
                wait = self._starts[0] + self._window - now
                if now + wait > deadline:
                    raise RateLimited("request rate limit reached")
            await asyncio.sleep(wait)
