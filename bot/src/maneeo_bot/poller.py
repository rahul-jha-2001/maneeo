"""Outbox poller (filled in by the next task)."""

import asyncio
from typing import Any


class Poller:
    def __init__(self, registry: Any, sessionmaker: Any, runner: Any, interval: float) -> None:
        self._interval = interval

    async def run_once(self) -> int:
        return 0

    async def run_forever(self) -> None:
        while True:
            await asyncio.sleep(self._interval)
