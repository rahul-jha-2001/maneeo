import re
from pathlib import Path


def test_agent_imports_no_retail_code() -> None:
    root = Path(__file__).parents[2] / "src" / "bot" / "agent"
    forbidden = re.compile(
        r"^\s*(from|import)\s+(src\.(orders|catalog|customers|billing|inventory)|sqlalchemy)\b",
        re.M,
    )
    assert root.is_dir()
    assert [path.name for path in root.glob("*.py") if forbidden.search(path.read_text())] == []
