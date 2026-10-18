#!/usr/bin/env bash
# Places the on-device embedding model (DINOv2-small ONNX, ~88 MB, Apache-2.0,
# the same file the backend serves as dinov2-small-onnx-v1) at
# unknown/assets/models/dinov2-small.onnx. The file is gitignored; run this
# before `flutter build` / `flutter run` so the app bundles it.
#
#   EMBEDDING_MODEL_PATH=/path/to/dinov2-small.onnx scripts/fetch_local_model.sh
set -euo pipefail

src="${EMBEDDING_MODEL_PATH:-/home/rahul/some-shit-embeddings/backend/models/dinov2-small.onnx}"
dest_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/assets/models"
dest="$dest_dir/dinov2-small.onnx"

if [[ ! -f "$src" ]]; then
  echo "error: model not found at $src (set EMBEDDING_MODEL_PATH)" >&2
  exit 1
fi

mkdir -p "$dest_dir"
tmp="$dest.tmp"
cp "$src" "$tmp"
mv "$tmp" "$dest"
echo "copied $(du -h "$dest" | cut -f1) model to $dest"
