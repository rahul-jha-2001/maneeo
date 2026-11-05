# maneeo-bot

The Maneeo WhatsApp ordering bot: a small FastAPI service with its own Postgres
database. It talks to the Maneeo backend only through the `/api/v1/bot/*` HTTP API
using a store bot key. It never imports the backend code.

## Databases

The backend Postgres (`backend/docker-compose.yml`, port 5434, user `postgres`,
password `postgres`) serves both databases. Create them once:

```bash
docker start maneeo-backend-db
docker exec maneeo-backend-db createdb -U postgres maneeo_bot
docker exec maneeo-backend-db createdb -U postgres maneeo_bot_test
```

## Environment (`bot/.env`)

```
BOT_DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot
MANEEO_API_URL=http://127.0.0.1:8000
MANEEO_BOT_KEYS=mbk_...
BOT_INBOUND_TOKEN=...
BOT_POLL_SECONDS=5
```

`MANEEO_BOT_KEYS` is a comma-separated list. At startup each key calls
`GET /api/v1/bot/store` to learn its store. A bot key is created by the store owner
with `POST /api/v1/bot-keys`. Never commit `.env` or print a key.

## Run

```bash
uv sync
uv run alembic upgrade head
uv run uvicorn --app-dir src maneeo_bot.app:create_app --factory --host 127.0.0.1 --port 8090
```

## Test

The four real-model tests in `test_agent_llm_understand.py` make paid LLM calls, so
they run only with `RUN_LLM_TESTS=1` (and the provider key) set.

```bash
BOT_DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot_test \
  uv run pytest
```

Tests never call Sarvam or Anthropic: they use the plain parser.

## Playground

A browser chat for trying the agent. Dev only.

```bash
# Offline: real graph, catalogue.json, in-memory conversations and a fake order API
PYTHONPATH=src uv run python -m scripts.agent_playground          # http://127.0.0.1:8077

# Live: proxies to the running bot service, so orders reach a real store, and polls
# /pending every 3 s to show status messages (accepted, packed, returned...)
BOT_INBOUND_TOKEN=... PYTHONPATH=src uv run python -m scripts.agent_playground \
  --live --store-id <store uuid>          # BOT_URL defaults to http://127.0.0.1:8090
```
