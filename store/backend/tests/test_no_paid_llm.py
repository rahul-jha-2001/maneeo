"""Tests never reach a paid LLM, whatever keys store/backend/.env holds."""

import os

import pytest

from src.bot.agent import llm_understand


@pytest.mark.skipif(os.environ.get("RUN_LLM_TESTS") == "1", reason="paid LLM tests opted in")
def test_llm_reads_as_unconfigured_outside_tests_bot() -> None:
    # Lives outside tests/bot on purpose: the guard must cover every test, including
    # ones that boot src.main with BOT_ENABLED=true.
    assert llm_understand.llm_configured() is False
