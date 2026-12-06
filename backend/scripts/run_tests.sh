#!/usr/bin/env bash
set -euo pipefail

# Always unset ROS/system PYTHONPATH to avoid polluting Python 3.13 virtual environment
unset PYTHONPATH

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${BACKEND_DIR}"

VENV_DIR="${BACKEND_DIR}/.venv"
if [ ! -d "${VENV_DIR}" ]; then
  echo "Virtualenv not found at ${VENV_DIR}, please create it or run 'uv sync'."
  exit 1
fi

# compose.yml is the production stack (no database); the test Postgres lives here.
COMPOSE=(docker compose -f "${BACKEND_DIR}/compose-testing.yml")

echo "==> Ensuring PostgreSQL container is running and healthy..."
"${COMPOSE[@]}" up -d --wait postgres

echo "==> Ensuring retail_db_test database exists..."
"${COMPOSE[@]}" exec -T postgres psql -U postgres -d postgres -tc "SELECT 1 FROM pg_database WHERE datname = 'retail_db_test'" | grep -q 1 || \
  "${COMPOSE[@]}" exec -T postgres psql -U postgres -d postgres -c "CREATE DATABASE retail_db_test;"

TEST_DB_URL="postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test"

echo "==> Running migrations on test database..."
DATABASE_URL="${TEST_DB_URL}" "${VENV_DIR}/bin/alembic" upgrade head

echo "==> Checking for ungenerated Alembic migrations..."
DATABASE_URL="${TEST_DB_URL}" "${VENV_DIR}/bin/alembic" check

echo "==> Checking code formatting (ruff format --check)..."
"${VENV_DIR}/bin/ruff" format --check src tests

echo "==> Checking code linter (ruff check)..."
"${VENV_DIR}/bin/ruff" check src tests

echo "==> Checking static types (mypy src tests)..."
"${VENV_DIR}/bin/mypy" src tests

echo "==> Running pytest test suite..."
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 \
DATABASE_URL="${TEST_DB_URL}" \
"${VENV_DIR}/bin/pytest" -p asyncio -p anyio -v "$@"

echo "==> All checks and tests passed successfully!"
