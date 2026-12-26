"""Generate the Dart preprocessing parity fixtures.

Run from backend/: python scripts/make_embedding_parity_fixture.py
Set EMBEDDING_MODEL_PATH to also write the full embed() vector per case.

Cases (store/app/test/fixtures/embedding/):
- parity.jpg      committed sample, 400x300 JPEG (not regenerated)
- portrait.png    300x520 lossless, high-frequency (isolates resize from JPEG)
- portrait.jpg    same pixels as portrait.png, JPEG q90 (JPEG-decoder floor)
- large.png       2400x1800 lossless, high-frequency (strong downscale ~7x)
Each case gets <name>_expected.json (parity.jpg keeps parity_expected.json).
"""

import json
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from src.visual.embedder import OnnxEmbedder, _preprocess  # noqa: E402

FIXTURE_DIR = Path(__file__).resolve().parents[2] / "app" / "test" / "fixtures" / "embedding"

# (channel, y, x) points in the 224x224 crop: all channels, corners, centre, edges.
SAMPLE_POINTS = [
    (c, y, x)
    for c in range(3)
    for (y, x) in [
        (0, 0),
        (0, 223),
        (223, 0),
        (223, 223),
        (112, 112),
        (50, 170),
        (180, 40),
        (100, 200),
    ]
]


def high_frequency_image(width: int, height: int, seed: int) -> Image.Image:
    """Seeded stripes, checkers, text-like blocks and barcode bars (no noise)."""
    rng = np.random.default_rng(seed)
    img = Image.new("RGB", (width, height), (235, 230, 220))
    d = ImageDraw.Draw(img)
    unit = max(2, min(width, height) // 150)
    for _ in range(max(150, width * height // 2500)):
        x0 = int(rng.integers(0, width))
        y0 = int(rng.integers(0, height))
        w = int(rng.integers(unit * 3, unit * 40))
        h = int(rng.integers(unit * 3, unit * 40))
        color = tuple(int(v) for v in rng.integers(0, 256, 3))
        kind = int(rng.integers(0, 3))
        if kind == 0:
            d.rectangle((x0, y0, x0 + w, y0 + h), fill=color)
        elif kind == 1:  # barcode bars
            for i in range(0, w, unit * 2):
                d.rectangle((x0 + i, y0, x0 + i + unit, y0 + h), fill=color)
        else:  # fine checker
            for i in range(0, w, unit):
                for j in range(0, h, unit):
                    if (i // unit + j // unit) % 2 == 0:
                        d.rectangle(
                            (x0 + i, y0 + j, x0 + i + unit - 1, y0 + j + unit - 1), fill=color
                        )
    return img


def write_case(name: str, expected_name: str, model: OnnxEmbedder | None) -> None:
    data = (FIXTURE_DIR / name).read_bytes()
    tensor = _preprocess(data)
    flat = tensor.reshape(-1)
    expected: dict[str, object] = {
        "first": [float(v) for v in flat[:32]],
        "mean": float(flat.mean()),
        "sum": float(flat.sum()),
        "samples": [
            {"c": c, "y": y, "x": x, "v": float(tensor[0, c, y, x])} for (c, y, x) in SAMPLE_POINTS
        ],
    }
    if model is not None:
        expected["vector"] = model.embed(data)
    (FIXTURE_DIR / expected_name).write_text(json.dumps(expected))
    print(f"wrote {FIXTURE_DIR / expected_name}")


def main() -> None:
    portrait = high_frequency_image(300, 520, seed=11)
    portrait.save(FIXTURE_DIR / "portrait.png", optimize=True)
    portrait.save(FIXTURE_DIR / "portrait.jpg", quality=90)
    high_frequency_image(2400, 1800, seed=12).save(FIXTURE_DIR / "large.png", optimize=True)

    model_path = os.environ.get("EMBEDDING_MODEL_PATH")
    model = OnnxEmbedder(model_path) if model_path else None
    write_case("parity.jpg", "parity_expected.json", model)
    for name in ("portrait.png", "portrait.jpg", "large.png"):
        write_case(
            name, name.rsplit(".", 1)[0] + "_" + name.rsplit(".", 1)[1] + "_expected.json", model
        )


if __name__ == "__main__":
    main()
