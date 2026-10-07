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

echo "Running ruff check..."
"${VENV_DIR}/bin/ruff" check src tests

echo "Running mypy..."
"${VENV_DIR}/bin/mypy" src

echo "Running pytest..."
"${VENV_DIR}/bin/pytest" -v "$@"

echo "All checks and tests passed successfully!"
