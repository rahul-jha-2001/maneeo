#!/usr/bin/env sh
set -eu

exec uvicorn src.main:app --host 0.0.0.0 --port "${PORT:-8080}" --workers 1
