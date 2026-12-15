#!/usr/bin/env sh
# Build, then serve frontend/dist at http://127.0.0.1:${PORT:-8080}
set -eu
cd "$(dirname "$0")/.."
sh scripts/build.sh
echo "Serving on http://127.0.0.1:${PORT:-8080}  (Ctrl+C to stop)"
exec env -u PYTHONPATH python3 -m http.server "${PORT:-8080}" --bind 127.0.0.1 --directory dist
