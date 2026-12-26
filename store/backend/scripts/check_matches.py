"""Hand check of the embedding model on a folder of your own photos.

Layout: <folder>/<item name>/<photo>.jpg  (at least 2 photos per item).
The first photo (alphabetical) of each item is the reference; every other photo
is a query. Prints top-1 and top-5 hits and the score of each query's best match.

Usage: EMBEDDING_MODEL_PATH=models/dinov2-small.onnx python scripts/check_matches.py <folder>
"""

import os
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from src.visual.embedder import OnnxEmbedder  # noqa: E402


def main() -> None:
    model = os.environ.get("EMBEDDING_MODEL_PATH")
    if not model or len(sys.argv) != 2:
        raise SystemExit(__doc__)
    folder = Path(sys.argv[1])
    embedder = OnnxEmbedder(model)

    items: dict[str, list[Path]] = {}
    for item in sorted(p for p in folder.iterdir() if p.is_dir()):
        photos = sorted(f for f in item.iterdir() if f.suffix.lower() in {".jpg", ".jpeg", ".png"})
        if len(photos) >= 2:
            items[item.name] = photos
    if len(items) < 2:
        raise SystemExit("Need at least 2 items with 2 or more photos each")

    names = list(items)
    gallery = np.stack([embedder.embed(items[n][0].read_bytes()) for n in names])
    top1 = top5 = total = 0
    for name in names:
        for photo in items[name][1:]:
            scores = gallery @ np.asarray(embedder.embed(photo.read_bytes()), dtype=np.float32)
            order = np.argsort(-scores)
            ranked = [names[i] for i in order]
            total += 1
            top1 += ranked[0] == name
            top5 += name in ranked[:5]
            print(f"{name:28} {photo.name:20} best={ranked[0]:28} score={scores[order[0]]:.3f}")
    print(f"\nqueries={total}  top-1={top1}/{total}  top-5={top5}/{total}")


if __name__ == "__main__":
    main()
