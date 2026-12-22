#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: backend_checks.sh <project_dir> <db_name>" >&2
  exit 2
fi

project_dir="$1"
db_name="$2"

if [[ ! "$db_name" =~ ^[a-z0-9_]+$ ]]; then
  echo "Invalid database name: $db_name" >&2
  exit 2
fi

# Keep the virtual environment outside the mounted repo so host .venv folders
# are never modified when running this script locally via docker run.
export UV_PROJECT_ENVIRONMENT=/opt/venv
export UV_CACHE_DIR=/tmp/uv-cache

# The test suites connect to localhost:5434 directly.
POSTGRES_PASSWORD=postgres PGPORT=5434 docker-entrypoint.sh postgres -p 5434 &
pg_pid=$!
trap 'kill "$pg_pid" 2>/dev/null || true' EXIT

ready=0
for _ in $(seq 1 60); do
  if pg_isready -h localhost -p 5434 -U postgres >/dev/null 2>&1; then
    ready=1
    break
  fi
  if ! kill -0 "$pg_pid" 2>/dev/null; then
    echo "Postgres exited before becoming ready" >&2
    exit 1
  fi
  sleep 1
done

if [[ "$ready" -ne 1 ]]; then
  echo "Postgres did not become ready on localhost:5434 within 60 seconds" >&2
  exit 1
fi

if ! PGPASSWORD=postgres psql -h localhost -p 5434 -U postgres -d postgres -tAc \
  "SELECT 1 FROM pg_database WHERE datname = '${db_name}'" | grep -qx 1; then
  PGPASSWORD=postgres psql -h localhost -p 5434 -U postgres -d postgres -v ON_ERROR_STOP=1 \
    -c "CREATE DATABASE \"${db_name}\";"
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends curl ca-certificates
rm -rf /var/lib/apt/lists/*

export UV_INSTALL_DIR=/usr/local/bin
curl -LsSf https://astral.sh/uv/0.9.8/install.sh | sh

cd "$project_dir"
uv sync --locked --python 3.13

export DATABASE_URL="postgresql+psycopg://postgres:postgres@localhost:5434/${db_name}"

uv run --no-sync alembic upgrade head
uv run --no-sync alembic check
uv run --no-sync ruff format --check src tests
uv run --no-sync ruff check src tests
uv run --no-sync mypy src tests
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 uv run --no-sync pytest -q -p asyncio -p anyio
