# Move the WhatsApp bot into the backend

Status: draft for review (2026-11-21).
Replaces: `2026-11-20-bot-backend-merge-design.md` (on `backup/bot-merge-before-rollback-20261121`, rolled back).

## Why

Running the bot as its own service costs more than it gives us right now:

- Two deployments, two databases, two Alembic histories, two `.env` files.
- Per-store bot keys (`MANEEO_BOT_KEYS`) have to be created in the backend and copied into the bot.
- Every agent action is an HTTP call to `/api/v1/bot/*`, with its own retries, error mapping, and mirrored Pydantic types (`bot/src/maneeo_bot/api_types.py` copies `store/backend/src/bot_api/schemas.py`).

Meanwhile the LLM only does one thing: it parses customer text into items (`agent/llm_understand.py`). Code makes every other decision. Nothing in the agent needs its own service.

## Decisions

| Topic | Decision |
|---|---|
| Scope | Lean move. Same runtime behaviour as today. No Cloud Tasks, inbox table, leases or OIDC worker routes. |
| Code location | Bot runtime code moves to `store/backend/src/bot/`. The `bot/` project is removed. |
| Retail access | The agent only talks to a `RetailPort` interface. `LocalRetailAdapter` implements it with backend services in the same process. |
| HTTP bot API | Removed: `/api/v1/bot/*`, `X-Bot-Key` auth, bot-key admin, the `bot_keys` table, and the bot's `ManeeoClient`. |
| Database | One database. Bot tables join the backend's Alembic history. Old local bot data is not imported. |
| Background loops | Outbox poller and WhatsApp sender run in the backend lifespan. Cloud Run: `--min-instances=1 --no-cpu-throttling`. |
| Store routing | Still the `WHATSAPP_NUMBERS` env var (`phone_number_id:store_uuid,...`). |

Out of scope: changes to agent behaviour, a `whatsapp_channels` table, durable task queues, multiple Meta apps.

## Target shape

```
Meta ──► /whatsapp/webhook ──► BotService.handle ──► AgentRunner (LangGraph)
                                     │                     │
                                     │                     ▼
                                     │               RetailPort  ◄── Poller (loop)
                                     │                     │
                                     ▼                     ▼
                         bot_conversations      LocalRetailAdapter
                         bot_chat_messages             │
                         LangGraph checkpoints         ▼
                                     ▲          OrderService, catalogue,
                                     │          customers, bot_outbox
                          WhatsAppSender (loop)
                                     │
                                     ▼
                                   Meta
```

Everything runs in one FastAPI app with one database.

## Module layout

```
store/backend/src/bot/
  agent/            # moved as is: graph, parser, matcher, cart, amounts, grounding,
                    # presenters, prompts, llm_understand, rate_limit, runner, messages, ...
  whatsapp/         # moved as is: gateway, client, sender
  retail/
    port.py         # RetailPort protocol + error types (new)
    local.py        # LocalRetailAdapter (new)
    placement.py    # place_bot_order, pulled out of bot_api/router.py
    catalogue.py    # from bot_api/catalogue.py
    views.py        # from bot_api/views.py
    schemas.py      # from bot_api/schemas.py (the only copy of these types now)
    outbox.py       # from bot_api/outbox.py
    models.py       # BotOutboxEvent (BotKey removed)
  models.py         # BotConversation, BotChatMessage
  conversations.py  # moved
  service.py        # BotService + StoreRegistry (registry rebuilt, see below)
  poller.py         # moved, uses RetailPort
  status_messages.py
  routes.py         # /whatsapp/webhook (via whatsapp/gateway), /bot/messages, /bot/pending
  lifespan.py       # starts and stops the poller, sender and checkpointer
```

`src/bot_api/` is removed. `src/orders/notifications.py` imports `write_status_event` from `src.bot.retail.outbox`.

Removed duplicates, replaced by the backend's own versions:
- `maneeo_bot/phones.py` → `normalize_phone_number` (backend, `src/shared/security.py`). Same rule, but it raises `ValidationException` instead of `InvalidPhone`, so the `except InvalidPhone` in `whatsapp/gateway.py` and the dev `/bot/messages` route change to catch `ValidationException`.
- `maneeo_bot/money.py` → `src/shared/money.py`. The parity test is no longer needed.
- `maneeo_bot/api_types.py` → `src/bot/retail/schemas.py`.
- `maneeo_bot/config.py` → fields added to `src/shared/config.py`.
- `maneeo_bot/db.py` → `src/shared/database.py`.

## The adapter

### Interface

The port is bound to one store, like today's per-key client. Method names and return types stay the same as `ManeeoClient`, so the graph, service and poller only need their imports changed.

```python
# src/bot/retail/port.py
class RetailPort(Protocol):
    store_id: uuid.UUID

    async def store_name(self) -> str: ...
    async def catalogue(self) -> BotCatalogue: ...
    async def customer(self, phone: str) -> BotCustomer: ...
    async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]: ...
    async def place_order(self, order: PlaceOrder, idempotency_key: uuid.UUID) -> BotOrder: ...
    async def outbox(self, limit: int = 50) -> list[OutboxEvent]: ...
    async def ack(self, ids: list[int]) -> int: ...


class RetailUnavailable(Exception): ...          # was BackendUnavailable

class RetailRefused(Exception):                  # was BotApiError
    code: str
    details: dict[str, Any]

class OrderTotalChanged(RetailRefused):          # unchanged meaning
    total_paise: int
    lines: list[dict[str, Any]]
```

`OrderApi` in `graph.py` becomes a reference to `RetailPort` (the graph only uses `place_order` and `customer_orders`). The graph's `except` clauses keep the same three cases, using the new names.

The port is the only seam between the agent and retail code. Agent modules must not import `src.orders`, `src.catalog`, `src.customers` or SQLAlchemy models. A test enforces this (see Tests).

### LocalRetailAdapter

`LocalRetailAdapter(store_id, session_factory, push_sender)`

- **Its own short session per call.** `BotService.handle` holds a `FOR UPDATE` lock on the conversation row for the whole turn, including the LLM call. Retail reads and the order commit must not join that transaction. Each adapter method opens `async_session_factory()`, does its work, and commits or rolls back before returning.
- **catalogue()** calls `load_revisions`. If the revisions match the cached copy, it returns the cache; otherwise it calls `load_bot_catalogue` and caches the result. This is the same behaviour as today's ETag cache, without HTTP.
- **customer() / customer_orders()** call `load_customer`, `OrderService.open_orders_for` / `recent_completed_for`, `bill_totals` and `to_bot_order`, exactly as the route handlers do now.
- **place_order()** calls `placement.place_bot_order` (below). After commit it schedules `notify_new_order(order.id, push_sender)` with `asyncio.create_task`, keeping a reference to the task so it isn't garbage-collected. A push failure never affects the order.
- **outbox() / ack()** call `pending_events` / `ack_events` for `self.store_id`.
- **Error translation**, in one place:
  - `OrderTotalChangedException` → `OrderTotalChanged(total_paise, lines)`
  - any other backend `AppException` (validation, not found, conflict) → `RetailRefused(code, details)`
  - `sqlalchemy.exc.OperationalError`, `DBAPIError` and timeouts → `RetailUnavailable`
- **No retries.** `ManeeoClient` retried connection errors and 5xx responses up to 3 times (0.2 s, then 0.5 s) before giving up. That covered network blips between two services, which no longer exist. The adapter doesn't retry: a database error becomes `RetailUnavailable` straight away, and the customer gets the existing "system mein dikkat" reply. `place_order` stays safe to repeat because the customer's next "confirm" tap reuses the same idempotency key.

### Placement service

`bot_api/router.py::place_bot_order` currently does the idempotency claim, `OrderService.place`, the expected-total check, storing the response, the commit and the push notification. This moves into:

```python
# src/bot/retail/placement.py
async def place_bot_order(
    db: AsyncSession, *, store_id: uuid.UUID, payload: PlaceOrder, idempotency_key: uuid.UUID
) -> tuple[BotOrder, bool]:   # (order, created_now)
```

- Keep the `bot_order` idempotency scope, `route_template="/api/v1/bot/orders"` and the canonical request hash exactly as they are. Placement is still deduplicated by `(store, key, body)`, and existing idempotency rows stay valid.
- Replay: when the claim already exists, parse the stored response body back into `BotOrder` and return `created_now=False`. No push on replay.
- Total changed: raise `OrderTotalChangedException` **before** the claim is completed. The caller rolls back, so neither the order nor the claim is kept. This matches today's behaviour: the same key can be used again once the new total has been confirmed.

## Store routing

`StoreRegistry.from_keys` (one HTTP client per bot key) is replaced by:

```python
StoreRegistry.from_numbers(WhatsAppNumbers, session_factory, push_sender)
```

At startup it loads each mapped store's name in one query and builds one `LocalRetailAdapter` per store. A mapped store id that doesn't exist fails startup with a clear error, instead of silently dropping messages. `registry.port(store_id)` replaces `registry.client(store_id)`, and `UnknownStore` stays as it is.

The store comes only from the verified webhook's `phone_number_id` (or from the token-protected dev endpoint). Nothing the LLM outputs can choose a store or a customer.

## Endpoints after the merge

| Route | Auth | Purpose |
|---|---|---|
| `GET /whatsapp/webhook` | Meta verify token | Meta webhook verification |
| `POST /whatsapp/webhook` | `X-Hub-Signature-256` | Incoming customer messages |
| `POST /bot/messages` | `BOT_INBOUND_TOKEN` bearer | Dev/test: send a message as a customer (agent playground live mode) |
| `GET /bot/pending` | `BOT_INBOUND_TOKEN` bearer | Dev/test: collect queued replies and status messages |
| `GET /health` | none | Already exists in the backend; the bot's copy is dropped |

If `BOT_INBOUND_TOKEN` is unset, the two dev routes return 401, which is today's behaviour. They are registered under `/bot/` so they can't clash with retail routes.

Removed: all of `/api/v1/bot/*` and `POST/GET/DELETE /api/v1/bot-keys`. The Flutter app calls neither (checked: no references in `app/lib`).

## Database

New backend Alembic revision(s) on top of `d1e2f3a4b5c6`:

1. Create `bot_conversations` and `bot_chat_messages`. Columns, checks and indexes are the same as the bot's two current migrations; only the table names change, to avoid clashing with anything generic. `bot_chat_messages.conversation_id` keeps its FK with `ON DELETE CASCADE`. Add an FK `bot_conversations.store_id → stores.id`; it can be enforced now because the bot shares the database.
2. Drop `bot_keys`. The backend's tests own this table and there's no production data to keep.

`orders.conversation_id` stays a plain UUID with no FK. It is informational, and an FK would tie order history to chat retention.

**LangGraph checkpoints.** `AsyncPostgresSaver` uses the same database, through a URL derived from `DATABASE_URL` with `postgresql+psycopg://` changed to `postgresql://`. `saver.setup()` still runs at startup; it is idempotent and creates `checkpoints`, `checkpoint_blobs`, `checkpoint_writes` and `checkpoint_migrations`. These tables belong to the library, not to us:

- `store/backend/alembic/env.py` gets an `include_object` hook that skips these four tables. Without it, the `alembic check` step in `scripts/run_tests.sh` would report them as drift.
- They stay in the `public` schema. A separate schema is possible later if it's ever needed.

**Bot database.** The `maneeo_bot` / `maneeo_bot_test` databases and `bot/alembic/` are removed. Local dev data (about 16 conversations) is dropped on purpose.

**Connections.** One customer turn uses: one SQLAlchemy connection holding the conversation lock, one short connection per adapter call, and the checkpointer's single shared connection. That is the same as today's two services combined, now against one Postgres. `src/shared/database.py` uses SQLAlchemy's default pool (5 + 10 overflow = 15). That is already below Cloud Run's `concurrency=16` before the bot is added. Set `pool_size` and `max_overflow` explicitly (for example 10 + 10) and keep `max-instances × 20 + checkpointer connections` under the Cloud SQL connection limit.

## Background loops

`src/bot/lifespan.py` provides an async context manager that the backend's `lifespan` enters:

- Opens the checkpointer, builds `AgentRunner`, `StoreRegistry`, `BotService`, and the LLM understander if a key is set.
- Starts `Poller.run_forever()`, and starts `WhatsAppSender.run_forever()` when `WHATSAPP_NUMBERS` and `WHATSAPP_ACCESS_TOKEN` are set.
- Cancels them and closes the checkpointer on shutdown.

Controlled by `BOT_ENABLED` (default `false`). When it's off, none of this starts, the webhook returns 503 (as it does now when it isn't configured), and the dev routes return 503. This keeps the retail tests, the migration job and anyone not working on the bot free of LangGraph and Meta setup.

Running several instances is safe with the current code:
- The sender locks rows with `FOR UPDATE SKIP LOCKED`, so two instances never send the same row.
- The poller can read the same outbox event in two instances, but `record_out` inserts with `ON CONFLICT DO NOTHING` on `(store_id, outbox_event_id)`, and the returned-order thread reset only runs when the insert was new. At worst both instances call `ack` for the same id, which is harmless.

## Configuration

Added to `src/shared/config.py` (names unchanged from the bot unless noted):

```
BOT_ENABLED=false
BOT_INBOUND_TOKEN
BOT_POLL_SECONDS=5
AGENT_LLM_PROVIDER=sarvam | anthropic
AGENT_PARSE_MODEL
AGENT_LLM_TIMEOUT_SECONDS
AGENT_LLM_REQUESTS_PER_MINUTE
AGENT_LLM_MAX_CONCURRENT
AGENT_LLM_MAX_QUEUE_WAIT_SECONDS
SARVAM_API_KEY
WHATSAPP_NUMBERS
WHATSAPP_ACCESS_TOKEN
WHATSAPP_APP_SECRET
WHATSAPP_VERIFY_TOKEN
WHATSAPP_GRAPH_VERSION
WHATSAPP_SEND_SECONDS
```

`ANTHROPIC_API_KEY` already exists in the backend settings and is reused.

Removed: `BOT_DATABASE_URL`, `MANEEO_API_URL`, `MANEEO_BOT_KEYS`.

`agent/llm_understand.py` reads settings from the backend's `get_settings()`.

## Dependencies

Add to `store/backend/pyproject.toml`: `langgraph`, `langgraph-checkpoint-postgres`, `langchain-anthropic`, `langchain-sarvam`, at the versions currently locked in `bot/uv.lock`. `httpx` moves from dev to main dependencies (the Meta Cloud API client uses it). Regenerate `store/backend/uv.lock`.

The image gets bigger (LangGraph + LangChain on top of onnxruntime). Measure memory use at idle and while handling a message before deploying (see Deploy).

## Offline tooling

`bot/scripts/` (agent_playground, agent_datagen, eval_agent_parse.py) and `bot/tests/agent_eval/` move to `store/backend/scripts/bot/` and `store/backend/tests/bot/agent_eval/`, with imports changed from `maneeo_bot.*` to `src.bot.*`. They are excluded from the Docker image via `.dockerignore`. The playground's live mode points at `/bot/messages` and `/bot/pending` on the backend.

## Tests

- **Move** `bot/tests/*` to `store/backend/tests/bot/`. Graph tests only change imports. `FakeOrderApi` becomes `FakeRetail`, which implements the full `RetailPort` in memory.
- **Replace `FakeBackend`** (the httpx MockTransport) in the service, app, poller and webhook tests with `FakeRetail`. These tests are about bot behaviour, not HTTP.
- **New adapter tests** (`test_local_retail_adapter.py`) against the real test DB:
  - catalogue cache hit and miss on revision change
  - placing an order creates exactly one order and one idempotency row
  - a replay with the same key returns the same order with no second push
  - `OrderTotalChanged` leaves no order and no claim, and the same key works after reconfirming
  - refusals map to `RetailRefused` with the backend's code
  - a cross-store adapter can't read another store's customer orders
- **Rewrite** `test_bot_place.py`, `test_bot_orders.py`, `test_bot_outbox.py` and `test_bot_catalogue.py` to call `placement` / adapter functions instead of HTTP routes. **Delete** `test_bot_auth.py` and `test_bot_keys.py`.
- **Boundary test:** no module under `src/bot/agent/` imports `src.orders`, `src.catalog`, `src.customers`, `src.billing`, `src.inventory` or `sqlalchemy`. (Today's `bot/tests/test_boundary.py` plays this role; keep its intent.)
- **Fix while moving:** `test_an_item_typed_at_the_summary_goes_into_the_cart` and `test_returned_order_reloads_the_cart` fail on `main` because `74d4180` added the customer-name step. Update them for that step, and fix the import-order lint error in `test_whatsapp_webhook.py`.
- The backend's pytest fixtures truncate retail tables. Add `bot_conversations`, `bot_chat_messages` and the checkpoint tables to that truncate list.
- `scripts/run_tests.sh` stays the single entry point; afterwards it covers the bot too.

## Deploy

`backend/deploy/release.sh`, service deploy:
- Add `--min-instances=1 --no-cpu-throttling` so the poller and sender loops keep running. This means one instance is always billed.
- Add secret references for `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN`, `BOT_INBOUND_TOKEN`, `SARVAM_API_KEY` (and `ANTHROPIC_API_KEY` if used), plus `BOT_ENABLED=true` and `WHATSAPP_NUMBERS`.
- Keep `--memory=1Gi` only if the measurement above shows enough headroom; otherwise use 2Gi.
- The migration job doesn't set `BOT_ENABLED`, so it never starts the loops.

`bootstrap.sh`: create the new secrets. Point the Meta webhook URL at `https://<service>/whatsapp/webhook`.

## Order of work

Each step leaves `scripts/run_tests.sh` green.

1. **Placement service.** Move placement out of `bot_api/router.py` into a function that the existing route calls. No behaviour change.
2. **Port and adapter.** Add `RetailPort`, error types and `LocalRetailAdapter` in the backend, with adapter tests. Nothing uses them yet.
3. **Move the bot code** into `src/bot/`, merge settings and dependencies, and wire the graph, service and poller to `RetailPort`. Move and adapt the bot tests, including the two broken ones.
4. **Database.** Add the bot table migration, the checkpoint exclusion in `env.py` and the truncate list.
5. **Lifespan and routes.** Add `BOT_ENABLED`, the loops and the webhook/dev routes in the backend app.
6. **Remove the old pieces.** Delete `/api/v1/bot/*`, bot keys (with a migration dropping `bot_keys`), `ManeeoClient`, and the `bot/` project and its databases. Update docs and READMEs.
7. **Deploy changes.** Update `release.sh` / `bootstrap.sh`, measure memory, then do a manual end-to-end run with a Meta test number (name step, order, cashier push, status message, returned-order cart).

## Risks

- **Memory and cold start.** LangGraph plus onnxruntime in one image. Mitigation: measure in step 7; with min-instances=1, cold starts only happen on scale-up.
- **The checkpointer's single connection** serializes checkpoint I/O across all conversations. That's no worse than today, but it now shares Postgres with retail traffic. If it shows up as a bottleneck, switch to `AsyncPostgresSaver` over a psycopg pool.
- **Webhook work in `BackgroundTasks`** is lost if the instance dies mid-turn, as it is today. Meta doesn't retry after a 200. This is accepted for now; the 11-20 spec's inbox design is the upgrade path if it becomes a problem.
- **Splitting the bot out later** means writing an `HttpRetailAdapter` against a new API. The port defines exactly which methods it needs, so that work stays bounded.

## Done when

- A signed WhatsApp message to a mapped number goes through the name step and places an order using only in-process calls, with no bot key and no HTTP call back to the backend.
- The same order placed twice with one idempotency key creates one order; a changed price still asks the customer to reconfirm.
- Status changes (accepted, packed, out for delivery, returned with cart reload) reach the customer through the poller and sender.
- `scripts/run_tests.sh` passes, covering retail and bot tests together, including the boundary test.
- `bot/`, `/api/v1/bot/*`, bot keys and the bot database are gone.
