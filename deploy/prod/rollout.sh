#!/usr/bin/env bash
set -euo pipefail
umask 077

if [[ $# -ne 3 ]]; then
  echo "Usage: rollout.sh <api_image> <frontend_image> <pharma_image>" >&2
  exit 2
fi

cd "$(dirname "$0")"

api_image="$1"
frontend_image="$2"
pharma_image="$3"

DEPLOY_ROOT=/opt/maneeo/deploy
install -d -m 700 "$DEPLOY_ROOT"

# Serialize concurrent rollouts so two merges close together never race.
exec 9>"$DEPLOY_ROOT/.lock"
flock -w 900 9

image_re='^asia-south1-docker\.pkg\.dev/[a-z0-9-]+/maneeo/maneeo-(api|frontend|pharma-api)[:@][A-Za-z0-9._:-]+$'
for img in "$api_image" "$frontend_image" "$pharma_image"; do
  if [[ ! "$img" =~ $image_re ]]; then
    echo "Refusing unexpected image reference: $img" >&2
    exit 2
  fi
done

# Pull runtime secrets straight from Secret Manager on the VM so they never
# pass through Cloud Build logs or artifacts.
gcloud secrets versions access latest --secret=maneeo-prod-runtime | python3 render_env.py .

DOCKER_CONFIG="$(mktemp -d)"
export DOCKER_CONFIG
trap 'rm -rf "$DOCKER_CONFIG"' EXIT
gcloud auth print-access-token |
  docker login -u oauth2accesstoken --password-stdin https://asia-south1-docker.pkg.dev

export MANEEO_IMAGE="$api_image"
export MANEEO_FRONTEND_IMAGE="$frontend_image"
export MANEEO_PHARMA_IMAGE="$pharma_image"
export MANEEO_ENV_FILE="$PWD/backend.env"

compose=(docker compose -p maneeo --env-file compose.env -f compose.yml -f compose.prod.yml)

"${compose[@]}" pull
"${compose[@]}" up -d --no-build --wait --wait-timeout 300
# Compose keeps nginx when only its inline config changes, and a reload
# reuses the config rendered at start. Recreate it to apply this release.
"${compose[@]}" up -d --no-build --no-deps --force-recreate --wait --wait-timeout 60 nginx
"${compose[@]}" exec -T api python -c "from urllib.request import urlopen; urlopen('http://localhost:8080/health/ready', timeout=5)"
"${compose[@]}" exec -T pharma-api python -c "from urllib.request import urlopen; urlopen('http://localhost:8080/health/ready', timeout=5)"

# Install or refresh the nightly database dump script and systemd timer.
install -D -m 0755 db-dump.sh /opt/maneeo/db-dump.sh
install -m 0644 maneeo-db-dump.service maneeo-db-dump.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now maneeo-db-dump.timer

# Only the active release needs backend.env on disk. Once health checks pass,
# remove backend.env from every other release folder.
current_release="$(pwd -P)"
find "$DEPLOY_ROOT" -mindepth 1 -maxdepth 1 -type d -name 'release.*' |
  while IFS= read -r dir; do
    if [[ "$(cd "$dir" && pwd -P)" != "$current_release" ]]; then
      rm -f -- "$dir/backend.env"
    fi
  done

# Keep this release and the two before it, and delete the rest.
find "$DEPLOY_ROOT" -mindepth 1 -maxdepth 1 -type d -name 'release.*' -printf '%T@ %f\n' |
  sort -rn | tail -n +4 | cut -d' ' -f2 |
  while IFS= read -r old; do rm -rf -- "$DEPLOY_ROOT/$old"; done
