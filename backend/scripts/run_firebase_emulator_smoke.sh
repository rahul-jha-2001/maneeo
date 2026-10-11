#!/usr/bin/env bash
set -euo pipefail

# Always unset ROS/system PYTHONPATH
unset PYTHONPATH

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${BACKEND_DIR}"
VENV_DIR="${BACKEND_DIR}/.venv"

if [ ! -d "${VENV_DIR}" ]; then
  echo "Virtualenv not found at ${VENV_DIR}, please create it or run 'uv sync'."
  exit 1
fi

export FIREBASE_AUTH_EMULATOR_HOST="${FIREBASE_AUTH_EMULATOR_HOST:-localhost:9099}"
export FIREBASE_PROJECT_ID="${FIREBASE_PROJECT_ID:-test-retail-project}"

# Check if emulator is already running
if curl -s "http://${FIREBASE_AUTH_EMULATOR_HOST}/" > /dev/null 2>&1; then
  echo "Firebase Auth emulator detected at ${FIREBASE_AUTH_EMULATOR_HOST}. Running smoke test directly..."
  PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 "${VENV_DIR}/bin/pytest" tests/smoke/test_firebase_emulator.py -v
  exit 0
fi

# If firebase CLI is available, use emulators:exec
if command -v firebase &> /dev/null; then
  echo "Starting Firebase Auth emulator via firebase CLI..."
  firebase emulators:exec --only auth --project "${FIREBASE_PROJECT_ID}" \
    "env PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 FIREBASE_AUTH_EMULATOR_HOST=${FIREBASE_AUTH_EMULATOR_HOST} FIREBASE_PROJECT_ID=${FIREBASE_PROJECT_ID} ${VENV_DIR}/bin/pytest tests/smoke/test_firebase_emulator.py -v"
  exit 0
fi

echo "Firebase Auth emulator is not running at ${FIREBASE_AUTH_EMULATOR_HOST} and firebase CLI is not installed."
echo "To run this smoke test, start the emulator with:"
echo "  firebase emulators:start --only auth"
echo "Or install firebase-tools with: npm install -g firebase-tools"
exit 1
