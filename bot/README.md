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

## Test with Meta WhatsApp Cloud API

The bot exposes `GET` and `POST /whatsapp/webhook`. The GET route verifies Meta's
callback challenge. The POST route checks `X-Hub-Signature-256` against the app
secret, queues the bot's reply, and the WhatsApp sender delivers pending messages.
The Meta access token and app secret are never returned by the API.

Add these values to `bot/.env` (do not commit this file):

```dotenv
WHATSAPP_NUMBERS=YOUR_META_PHONE_NUMBER_ID:YOUR_STORE_UUID
WHATSAPP_ACCESS_TOKEN=YOUR_META_ACCESS_TOKEN
WHATSAPP_APP_SECRET=YOUR_META_APP_SECRET
WHATSAPP_VERIFY_TOKEN=YOUR_RANDOM_VERIFY_TOKEN
WHATSAPP_GRAPH_VERSION=v23.0
```

The store UUID must belong to a store covered by `MANEEO_BOT_KEYS`. Create the
bot key through the backend as the store owner. Start the backend, Postgres and
bot, then expose local port `8090` through a public HTTPS tunnel, for example
`ngrok http 8090`. In the Meta app's WhatsApp webhook settings, set the callback
URL to `https://YOUR_TUNNEL_HOST/whatsapp/webhook` and enter the exact
`WHATSAPP_VERIFY_TOKEN` from `.env`. Subscribe to the `messages` field. Add a
test recipient in Meta, then send `hi` to the Meta test number from that phone.
The tunnel URL changes when a free tunnel restarts; update Meta's callback URL
when that happens.

This first gateway supports inbound text and interactive button/list replies.
Other inbound message types are ignored. The sender retries temporary Cloud API
failures on its next tick. Messages outside Meta's 24-hour customer service
window are marked failed without sending. An approved template is needed to
deliver those status updates; that is not wired yet. Test replies within a live
conversation first. Run a single bot instance for this test setup.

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
