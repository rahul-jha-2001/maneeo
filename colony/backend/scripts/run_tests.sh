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
docker exec "$container" psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$db'" | grep -q 1 ||
  docker exec "$container" psql -U postgres -qc "CREATE DATABASE $db"

export DATABASE_URL="postgresql+psycopg://postgres:postgres@localhost:5436/$db"
[ -d .venv ] || uv sync -q
bin=.venv/bin
$bin/alembic upgrade head
static_checks() {
  $bin/ruff format --check src tests && $bin/ruff check src tests && $bin/mypy src tests
}
checks=
if [ -z "${QUICK:-}" ]; then
  $bin/alembic check
  log="$(mktemp)"
  trap 'rm -f "$log"' EXIT
  static_checks >"$log" 2>&1 &
  checks=$!
fi
status=0
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 nice -n 10 $bin/pytest -p asyncio -p anyio -q "$@" || status=1
if [ -n "$checks" ]; then
  wait "$checks" || status=1
  cat "$log"
fi
exit "$status"
