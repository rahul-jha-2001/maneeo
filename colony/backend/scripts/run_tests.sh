#!/usr/bin/env bash
# Runs every backend check against a throwaway local Postgres.
#   scripts/run_tests.sh [pytest arguments]
#   QUICK=1 scripts/run_tests.sh tests/test_gate.py   # migrations and pytest only
# Several checkouts can share the container: set COLONY_TEST_DB to a name of your own
# that contains the word "test". At most three runs happen at once on this computer.
set -euo pipefail
unset PYTHONPATH
cd "$(dirname "${BASH_SOURCE[0]}")/.."

db="${COLONY_TEST_DB:-colony_db_test}"
[[ "$db" =~ ^[a-z0-9_]+$ ]] || { echo "Invalid database name: $db" >&2; exit 2; }

# One run per database, and three in total, so a small laptop stays usable.
exec 8>"/tmp/maneeo-colony-tests-$db.lock"
flock 8
while :; do
  exec 9>/tmp/maneeo-colony-tests-slot1.lock; flock -n 9 && break
  exec 9>/tmp/maneeo-colony-tests-slot2.lock; flock -n 9 && break
  exec 9>/tmp/maneeo-colony-tests-slot3.lock; flock -n 9 && break
  sleep 0.5
done

container=maneeo-colony-test-db
if ! docker start "$container" >/dev/null 2>&1; then
  docker run -d --name "$container" --memory 400m -p 127.0.0.1:5436:5432 \
    -e POSTGRES_PASSWORD=postgres postgres:17-alpine \
    -c fsync=off -c synchronous_commit=off -c full_page_writes=off >/dev/null  # throwaway data
fi
until docker exec "$container" psql -h 127.0.0.1 -U postgres -c 'select 1' >/dev/null 2>&1; do sleep 0.5; done
[ -d .venv ] || uv sync -q
bin=.venv/bin

url() { echo "postgresql+psycopg://postgres:postgres@localhost:5436/$1"; }
prepare() {
  docker exec "$container" psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$1'" | grep -q 1 ||
    docker exec "$container" psql -U postgres -qc "CREATE DATABASE $1"
  DATABASE_URL="$(url "$1")" $bin/alembic upgrade head
}
run_pytest() {  # database, then pytest arguments
  local database="$1"; shift
  DATABASE_URL="$(url "$database")" PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 \
    nice -n 10 $bin/pytest -p asyncio -p anyio -q "$@"
}

export DATABASE_URL; DATABASE_URL="$(url "$db")"
prepare "$db"
logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
static_checks() {
  $bin/ruff format --check src tests scripts && $bin/ruff check src tests scripts && $bin/mypy src tests
}
checks=
if [ -z "${QUICK:-}" ]; then
  $bin/alembic check
  static_checks >"$logs/static" 2>&1 &
  checks=$!
fi
status=0
if [ $# -gt 0 ]; then
  run_pytest "$db" "$@" || status=1
else
  # The whole suite: two halves, balanced by file size, each with its own database.
  prepare "${db}_half2"
  half1=() half2=() size1=0 size2=0
  while read -r size file; do
    if [ "$size1" -le "$size2" ]; then half1+=("$file"); size1=$((size1 + size))
    else half2+=("$file"); size2=$((size2 + size)); fi
  done < <(find tests -name 'test_*.py' -printf '%s %p\n' | sort -rn)
  run_pytest "${db}_half2" "${half2[@]}" >"$logs/half2" 2>&1 &
  second=$!
  run_pytest "$db" "${half1[@]}" || status=1
  wait "$second" || status=1
  cat "$logs/half2"
fi
if [ -n "$checks" ]; then
  wait "$checks" || status=1
  cat "$logs/static"
fi
exit "$status"
