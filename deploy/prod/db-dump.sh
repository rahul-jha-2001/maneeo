#!/usr/bin/env bash
# Nightly logical backup of the Maneeo production database to Cloud Storage.
# Supabase's transaction pooler (port 6543) cannot run pg_dump, so set
# DUMP_DATABASE_URL in maneeo-prod-runtime to the session pooler or direct
# connection URL; otherwise DATABASE_URL is used as a fallback.
set -euo pipefail
umask 077

_DUMP_TMPDIR=""

cleanup() {
  if [[ -n "${_DUMP_TMPDIR:-}" ]]; then
    rm -rf -- "$_DUMP_TMPDIR"
  fi
}

normalise_url() {
  local url="$1"
  if [[ "$url" =~ ^postgresql\+[^:/]+://(.*)$ ]]; then
    printf 'postgresql://%s\n' "${BASH_REMATCH[1]}"
  else
    printf '%s\n' "$url"
  fi
}

log_result() {
  logger -t maneeo-db-dump "$1"
}

main() {
  if [[ $# -ne 1 || -z "$1" ]]; then
    echo "Usage: db-dump.sh <bucket>" >&2
    exit 2
  fi
  local bucket="$1"

  _DUMP_TMPDIR="$(mktemp -d)"
  chmod 700 "$_DUMP_TMPDIR"
  trap cleanup EXIT

  local env_file dump_file
  env_file="$(mktemp "$_DUMP_TMPDIR/pg.env.XXXXXX")"
  chmod 600 "$env_file"
  dump_file="$_DUMP_TMPDIR/db.dump"

  local raw_secret db_url
  if ! raw_secret="$(gcloud secrets versions access latest --secret=maneeo-prod-runtime 2>/dev/null)"; then
    log_result '{"event":"db_dump","status":"failure","stage":"secret"}'
    exit 1
  fi
  if ! db_url="$(printf '%s' "$raw_secret" | python3 -c '
import json, sys
data = json.load(sys.stdin)
if not isinstance(data, dict):
    sys.exit(1)
raw_url = data.get("DUMP_DATABASE_URL")
if not isinstance(raw_url, str) or not raw_url.strip():
    raw_url = data.get("DATABASE_URL")
if not isinstance(raw_url, str):
    sys.exit(1)
url = raw_url.strip()
if not url or any(ch in url for ch in ("\n", "\r", "\0")):
    sys.exit(1)
print(url, end="")
' 2>/dev/null)"; then
    unset raw_secret
    log_result '{"event":"db_dump","status":"failure","stage":"secret"}'
    exit 1
  fi
  unset raw_secret

  local pg_url
  pg_url="$(normalise_url "$db_url")"
  unset db_url
  printf 'PGURL=%s\n' "$pg_url" > "$env_file"
  unset pg_url

  if ! docker run --rm \
    --env-file "$env_file" \
    -v "$_DUMP_TMPDIR:/out" \
    postgres:17-alpine \
    sh -c 'pg_dump --format=custom --no-owner --no-privileges --dbname="$PGURL" --file=/out/db.dump'; then
    log_result '{"event":"db_dump","status":"failure","stage":"dump"}'
    exit 1
  fi
  rm -f -- "$env_file"

  if [[ ! -s "$dump_file" ]]; then
    log_result '{"event":"db_dump","status":"failure","stage":"dump"}'
    exit 1
  fi

  local timestamp object
  timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
  object="gs://${bucket}/maneeo-${timestamp}.dump"
  if ! gcloud storage cp "$dump_file" "$object"; then
    log_result '{"event":"db_dump","status":"failure","stage":"upload"}'
    exit 1
  fi

  local bytes success_json
  bytes="$(stat -c%s "$dump_file")"
  success_json="$(OBJECT="$object" BYTES="$bytes" python3 -c '
import json, os
print(json.dumps({"event": "db_dump", "status": "success", "bytes": int(os.environ["BYTES"]), "object": os.environ["OBJECT"]}, separators=(",", ":")))
')"
  log_result "$success_json"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
