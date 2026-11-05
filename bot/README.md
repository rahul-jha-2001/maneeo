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

```bash
BOT_DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot_test \
  uv run pytest
```

Tests never call Sarvam or Anthropic: they use the plain parser.
