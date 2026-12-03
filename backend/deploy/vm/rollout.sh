#!/usr/bin/env bash
set -euo pipefail
image=${1:?Expected the GHCR image tag}
actor=${2:?Expected the GitHub actor}
# The workflow sends its short-lived, read-only registry token on stdin.
auth_dir=$(mktemp -d)
trap 'sudo -n rm -rf "$auth_dir"' EXIT
docker=(sudo -n docker --config "$auth_dir")
"${docker[@]}" login ghcr.io --username "$actor" --password-stdin
"${docker[@]}" pull "$image"

compose=(sudo -n env "MANEEO_IMAGE=$image" docker compose)
# Keep the previous API running if the database upgrade fails.
"${compose[@]}" run --rm --no-deps --pull never migrate
"${compose[@]}" up -d --no-build --no-deps api
for ((attempt=1; attempt<=30; attempt++)); do
  if "${compose[@]}" exec -T api python -c \
    "import urllib.request; urllib.request.urlopen('http://localhost:8080/health/ready', timeout=3)" 2>/dev/null; then
    # Nginx resolves the api container when it loads its configuration.
    if [[ -n $("${compose[@]}" ps -q nginx) ]]; then
      "${compose[@]}" exec -T nginx nginx -s reload
    fi
    echo "API ready: $image"
    exit 0
  fi
  sleep 2
done
echo "API readiness failed for $image" >&2
exit 1
