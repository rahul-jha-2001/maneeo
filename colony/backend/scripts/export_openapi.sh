#!/usr/bin/env bash
# Writes colony/shared/openapi.json and the TypeScript types made from it.
set -euo pipefail
unset PYTHONPATH
cd "$(dirname "${BASH_SOURCE[0]}")/.."
.venv/bin/python -c "import json; from src.main import app; print(json.dumps(app.openapi(), indent=1, ensure_ascii=False))" > ../shared/openapi.json
npx --yes openapi-typescript@7 ../shared/openapi.json -o ../shared/api.d.ts
