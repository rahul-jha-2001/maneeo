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
