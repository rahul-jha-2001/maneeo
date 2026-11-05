import re
from pathlib import Path


def test_no_module_imports_the_backend() -> None:
    root = Path(__file__).parents[1]
    offenders = [
        p
        for p in root.rglob("*.py")
        if ".venv" not in p.parts
        and re.search(r"^\s*(from|import)\s+src(\.|\s|$)", p.read_text(), re.M)
    ]
    assert offenders == []
