#!/usr/bin/env sh
# Build the website into website/dist. Pass --release to refuse placeholder config.
set -eu
cd "$(dirname "$0")/.."
env -u PYTHONPATH uv run --no-project --quiet --with 'pillow>=11,<13' python -I scripts/build.py "$@"
