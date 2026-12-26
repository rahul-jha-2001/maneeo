import re
import subprocess
import sys
from pathlib import Path

RETAIL_PACKAGES = ("orders", "catalog", "customers", "billing", "inventory")


def test_agent_imports_no_retail_code() -> None:
    root = Path(__file__).parents[2] / "src" / "bot" / "agent"
    forbidden = re.compile(
        r"^\s*(from|import)\s+(src\.(orders|catalog|customers|billing|inventory)|sqlalchemy)\b",
        re.M,
    )
    assert root.is_dir()
    assert [path.name for path in root.glob("*.py") if forbidden.search(path.read_text())] == []


def test_importing_the_agent_loads_no_retail_code() -> None:
    """The agent reaches retail code only through RetailPort, even indirectly.

    Runs in a fresh interpreter: this test process has already imported everything.
    """
    probe = (
        "import sys, src.bot.agent.graph, src.bot.agent.runner, src.bot.retail.port\n"
        f"bad = sorted(m for m in sys.modules if m.split('.')[:2] in "
        f"[['src', p] for p in {RETAIL_PACKAGES!r}])\n"
        "print('\\n'.join(bad))\n"
    )
    root = Path(__file__).parents[2]
    result = subprocess.run(
        [sys.executable, "-c", probe], cwd=root, capture_output=True, text=True, check=True
    )
    assert result.stdout.split() == []


def test_backend_without_the_bot_loads_no_langgraph() -> None:
    """BOT_ENABLED=false (and the migration job) should not pay for the agent stack."""
    probe = (
        "import sys, src.main\n"
        "print('\\n'.join(sorted(m for m in sys.modules "
        "if m.split('.')[0] in ('langgraph', 'langchain_core', 'langchain_anthropic'))))\n"
    )
    root = Path(__file__).parents[2]
    result = subprocess.run(
        [sys.executable, "-c", probe], cwd=root, capture_output=True, text=True, check=True
    )
    assert result.stdout.split() == []
