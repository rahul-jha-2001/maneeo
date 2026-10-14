"""Download the DINOv2-small ONNX model and record its source and licence.

Usage: python scripts/fetch_embedding_model.py [destination_dir]
Then set EMBEDDING_MODEL_PATH to the printed file path.
"""

import json
import sys
import urllib.request
from pathlib import Path

MODEL_URL = "https://huggingface.co/onnx-community/dinov2-small/resolve/main/onnx/model.onnx"
UPSTREAM_API = "https://huggingface.co/api/models/facebook/dinov2-small"
UA = {"User-Agent": "retail-backend-model-fetch/0.1"}


def _open(url: str) -> bytes:
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()


def main() -> None:
    dest = Path(sys.argv[1] if len(sys.argv) > 1 else "models").resolve()
    dest.mkdir(parents=True, exist_ok=True)
    meta = json.loads(_open(UPSTREAM_API))
    licence = (meta.get("cardData") or {}).get("license")
    if licence not in {"apache-2.0", "mit", "bsd-3-clause"}:
        raise SystemExit(f"Refusing to download: unexpected licence {licence!r}")
    model_path = dest / "dinov2-small.onnx"
    model_path.write_bytes(_open(MODEL_URL))
    (dest / "dinov2-small.source.json").write_text(
        json.dumps(
            {
                "model_url": MODEL_URL,
                "upstream": "facebook/dinov2-small",
                "licence": licence,
                "preprocessing": "resize shortest edge 256 (bicubic), centre-crop 224, "
                "ImageNet mean/std",
            },
            indent=2,
        )
    )
    print(f"Model: {model_path}  (licence: {licence})")
    print(f"export EMBEDDING_MODEL_PATH={model_path}")


if __name__ == "__main__":
    main()
