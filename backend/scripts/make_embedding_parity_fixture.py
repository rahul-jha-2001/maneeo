"""Generate the Dart preprocessing parity fixture.

Run from backend/: python scripts/make_embedding_parity_fixture.py
Set EMBEDDING_MODEL_PATH to also write the full embed() vector.
"""

import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from src.visual.embedder import OnnxEmbedder, _preprocess  # noqa: E402

FIXTURE_DIR = Path(__file__).resolve().parents[2] / "unknown" / "test" / "fixtures" / "embedding"


def main() -> None:
    data = (FIXTURE_DIR / "parity.jpg").read_bytes()
    flat = _preprocess(data).reshape(-1)
    expected: dict[str, object] = {
        "first": [float(v) for v in flat[:32]],
        "mean": float(flat.mean()),
        "sum": float(flat.sum()),
    }
    model_path = os.environ.get("EMBEDDING_MODEL_PATH")
    if model_path:
        expected["vector"] = OnnxEmbedder(model_path).embed(data)
    (FIXTURE_DIR / "parity_expected.json").write_text(json.dumps(expected))
    print(f"wrote {FIXTURE_DIR / 'parity_expected.json'}")


if __name__ == "__main__":
    main()
