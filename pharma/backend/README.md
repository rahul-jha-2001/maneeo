# Maneeo Pharmacy Backend (MVP)

Standalone FastAPI backend for Maneeo Pharmacy. All tables live in the PostgreSQL `pharma` schema with an independent Alembic history (`pharma.alembic_version`).

## Local development

```bash
cd pharma/backend
uv sync
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_test uv run --no-sync alembic upgrade head
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_test uv run --no-sync uvicorn src.main:app --reload --port 8081
```

## Running checks & tests

Uses the local test Postgres from `store/backend/compose-testing.yml` (port 5434) with database `pharma_db_test`:

```bash
pharma/backend/scripts/run_tests.sh
```

Quick pytest run:

```bash
cd pharma/backend
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_test uv run --no-sync pytest -p asyncio -p anyio -q
```

## Admin CLI

Run inside the `pharma-api` container (or locally with `DATABASE_URL` set):

```bash
python -m src.admin.cli find --slug <slug>
python -m src.admin.cli find --phone "<phone>"
python -m src.admin.cli suspend --slug <slug> --reason "<reason>" --admin <name>
python -m src.admin.cli unsuspend --slug <slug> --admin <name>
```

## Docker build & local smoke check

```bash
docker build -t pharma-api:dev pharma/backend
docker run --rm --network backend_default -e DATABASE_URL=postgresql+psycopg://postgres:postgres@postgres:5432/pharma_db_test -p 127.0.0.1:8090:8080 pharma-api:dev
curl -s http://localhost:8090/health/ready
```

## Production rollout (manual steps)

Before enabling the Phase 2 HTTPS nginx block for `pharma.maneeo.shop`:

1. Check free RAM on the VPS (`free -h`). There should be at least 300 MB free for `pharma-api`.
2. Add a DNS `A` record for `pharma.maneeo.shop` pointing at the VPS.
3. Merge and deploy (Phase 1: `pharma-migrate`, `pharma-api`, and the port-80 ACME webroot challenge).
4. On the VPS, issue the TLS certificate:
   ```bash
   docker compose -p maneeo run --rm certbot certonly --webroot -w /var/www/certbot -d pharma.maneeo.shop
   ```
5. In the Firebase console, register a web app for project `maneeo-848b2`, and put its `apiKey` and `appId` into `frontend/site.config.json` → `pharma.firebase`.
6. In Firebase Auth, add `pharma.maneeo.shop` to the authorized domains, and enable the Phone sign-in provider if it is not already on.
7. Set `pharma.whatsappNumber` in `frontend/site.config.json` once the pharmacy support number is chosen (leaving it empty hides WhatsApp buttons).
8. Publish a privacy policy that covers pharmacist and pharmacy data before onboarding real pharmacies (the existing `/privacy` covers only the shop app).
9. Enable Phase 2 of nginx (443 server block, 5-minute public cache, rate limiting, and `location /` proxying to `http://frontend:80`).
