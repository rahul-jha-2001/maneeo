# Maneeo Colony backend

FastAPI service for the society management product. All tables live in the PostgreSQL
`colony` schema with their own Alembic history. Design:
`docs/superpowers/specs/2026-12-27-colony-management-design.md`.

```bash
uv sync
scripts/run_tests.sh                          # every check, on a throwaway Postgres (port 5436)
QUICK=1 scripts/run_tests.sh tests/test_x.py  # migrations and pytest only
scripts/export_openapi.sh                     # refresh colony/shared after an API change
```

To try the apps without Firebase, run the API with a development-only login that accepts any
phone number (it refuses to start this way outside development):

```bash
DEV_LOGIN=1 ENVIRONMENT=development \
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5436/colony_dev \
.venv/bin/uvicorn src.main:app --port 8082
```

With the same `DATABASE_URL` set, `.venv/bin/python scripts/demo_flow.py` then adds a demo society,
walks through a visitor and a service request, and prints the phone numbers to sign in with.
