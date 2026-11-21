import os
from importlib import import_module

import pytest


@pytest.fixture(autouse=True)
def _no_paid_llm(monkeypatch: pytest.MonkeyPatch) -> None:
    if os.environ.get("RUN_LLM_TESTS") == "1":
        return
    try:
        lifespan = import_module("src.bot.lifespan")
    except ModuleNotFoundError as exc:
        if exc.name != "src.bot.lifespan":
            raise
    else:
        monkeypatch.setattr(lifespan, "llm_configured", lambda: False)
