# Bot Service Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Run the WhatsApp ordering agent as its own service in `bot/`. It has its own
database (chat history and checkpoints) and talks to the backend only through the
`/api/v1/bot/*` HTTP API. It completes the order step (pickup/delivery, address, summary,
place), Track order and Past orders, and delivers order status messages.

**Architecture:**
- `store/backend/src/agent/` moves unchanged into the package `maneeo_bot.agent` of a new uv
  project `bot/`.
- The graph gets the backend only through a small `OrderApi` protocol, passed in
  `AgentContext`. In production it is backed by `ManeeoClient` (httpx); in tests by a
  fake.
- A FastAPI app in the bot:
  - stores every message in its own Postgres database
  - runs the graph with an `AsyncPostgresSaver`
  - polls the backend outbox in the background

**Tech Stack:** Python 3.13, uv, FastAPI, httpx, SQLAlchemy 2.1 async + psycopg 3 (not asyncpg),
Alembic, LangGraph + `langgraph-checkpoint-postgres`, pytest.

**Spec:** `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` §6 (the
API this service calls) and §7 (this service). Design:
`docs/superpowers/specs/2026-11-03-whatsapp-orders-design.md` §1–2, "Committed stock
rules", "Track order", "Exits" (returned), "Customer messages", "Bot boundary".

**Depends on:** `docs/superpowers/plans/2026-11-04-bot-api-backend.md` being merged.

## Global Constraints

- **Imports:**
  - Code under `bot/` never imports `src.` (the backend package). Enforced in Task 1.
  - The backend never imports `maneeo_bot`.
- **Running bot tests:** `cd bot && unset PYTHONPATH && BOT_DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot_test uv run pytest`.
  - Check `free -h` first.
  - The backend Postgres from `backend/docker-compose.yml` serves both databases.
- **Lint and types:** `uv run ruff check . && uv run ruff format --check . && uv run mypy src` must be clean in `bot/`. Copy the ruff and mypy settings from `store/backend/pyproject.toml`.
- **Secrets:**
  - `MANEEO_BOT_KEYS`, `BOT_INBOUND_TOKEN` and `SARVAM_API_KEY` are `SecretStr` and are never logged or printed.
  - Never read or print `store/backend/.env`.
- **No paid calls in tests:** tests never call Sarvam or Anthropic. The LLM understander is replaced by the plain parser, as `tests/test_agent_conversation.py` does today.
- **Customer copy:** short Hinglish, matching the existing presenters. WhatsApp limits: button title ≤ 20 characters, ≤ 3 buttons, list row title ≤ 24 characters, ≤ 10 rows.
- **Commits:** every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Graph:** after the last task, run `graphify update .` from the repo root.

## Review Focus

1. **Confirm tapped twice, or Confirm retried after a timeout:** only one order is placed. The idempotency key is made before the Confirm interrupt and is stable across the node re-running (Task 5 test `test_confirm_twice_places_once`).
2. **The bot's and the backend's prices disagree:**
   - The 409 summary shows the backend's lines and total.
   - The next Confirm sends the backend's total, so there is no endless 409 loop (Task 5 test).
3. **An outbox event delivered twice** (crash after commit, before ack): one chat message (Task 8 test).
4. **A customer writes after 24 h of silence while an earlier order is still open:** a fresh greeting with an empty cart. Track order still lists the open order (Task 7 and Task 6 tests).
5. **The backend is down:**
   - A customer message gets "Abhi system mein dikkat hai, thodi der baad try karein" and is still stored.
   - The poller logs and continues on the next tick, and the process stays up (Task 7 and Task 8 tests).

---

## File structure

| File | Responsibility |
|---|---|
| `bot/pyproject.toml`, `bot/uv.lock` | Project `maneeo-bot`; agent deps move here |
| `bot/alembic.ini`, `bot/alembic/` | Bot database migrations |
| `bot/src/maneeo_bot/config.py` | `BotSettings` (env) |
| `bot/src/maneeo_bot/money.py` | `price_for_base_quantity` (copy of the backend's; parity test) |
| `bot/src/maneeo_bot/agent/` | Moved from `store/backend/src/agent/`, plus the new order nodes |
| `bot/src/maneeo_bot/api_types.py` | Pydantic mirrors of the backend's bot schemas, plus the `OrderApi` protocol |
| `bot/src/maneeo_bot/client.py` | `ManeeoClient`, `BotApiError`, `OrderTotalChanged` |
| `bot/src/maneeo_bot/catalogue.py` | `to_product_views(BotCatalogue) -> list[ProductView]` |
| `bot/src/maneeo_bot/db.py`, `models.py` | Engine/session; `Conversation`, `ChatMessage` |
| `bot/src/maneeo_bot/conversations.py` | Conversation and message storage |
| `bot/src/maneeo_bot/status_messages.py` | Outbox event → customer messages |
| `bot/src/maneeo_bot/service.py` | `BotService.handle` (one inbound message end to end) |
| `bot/src/maneeo_bot/poller.py` | Outbox poller |
| `bot/src/maneeo_bot/app.py` | FastAPI app and lifespan |
| `bot/scripts/` | Playground, eval and datagen, moved from `store/backend/scripts/` |
| `bot/tests/` | Moved agent tests, plus new tests |
| `store/backend/pyproject.toml`, `store/backend/uv.lock` | Drop the agent deps |

---

### Task 1: Move the agent into `bot/`

**Files:**
- Create: `bot/pyproject.toml`, `bot/src/maneeo_bot/__init__.py`, `bot/src/maneeo_bot/config.py`, `bot/src/maneeo_bot/money.py`, `bot/tests/test_boundary.py`, `bot/tests/test_money_parity.py`, `bot/README.md`
- Move (`git mv`):
  - `store/backend/src/agent/` → `bot/src/maneeo_bot/agent/`
  - `store/backend/tests/test_agent_*.py` and `store/backend/tests/agent_eval/` → `bot/tests/`
  - `store/backend/scripts/agent_playground/`, `store/backend/scripts/agent_datagen/` and `store/backend/scripts/eval_agent_parse.py` → `bot/scripts/`
- Modify: `store/backend/pyproject.toml` (remove `langchain-anthropic`, `langchain-sarvam`, `langgraph`, `langgraph-checkpoint-postgres`), `store/backend/src/shared/config.py` (remove the `AGENT_*` and `SARVAM_API_KEY` fields)

**Interfaces:**
- Produces:
  - `maneeo_bot.config.BotSettings`: the moved `AGENT_*` and `SARVAM_API_KEY` fields, plus `BOT_DATABASE_URL: str`, `MANEEO_API_URL: str = "http://127.0.0.1:8000"`, `MANEEO_BOT_KEYS: SecretStr | None`, `BOT_INBOUND_TOKEN: SecretStr | None`, `BOT_POLL_SECONDS: float = 5.0`.
  - `get_settings() -> BotSettings` (cached). It reads `bot/.env`.
  - `maneeo_bot.money.price_for_base_quantity(*, base_quantity, price_paise, priced_base_quantity) -> int`, the same body as the backend's.
- Imports and logging:
  - All `src.agent.` imports become `maneeo_bot.agent.`.
  - `src.shared.config` becomes `maneeo_bot.config`.
  - `src.shared.money` becomes `maneeo_bot.money`.
  - `src.shared.observability.logging.get_logger` becomes `logging.getLogger(__name__)`.
- Pytest config: `pythonpath = ["src", "."]`, `asyncio_mode = "auto"`.

- [ ] **Step 1: Write the boundary and parity tests**

```python
def test_no_module_imports_the_backend() -> None:
    root = Path(__file__).parents[1]
    offenders = [p for p in root.rglob("*.py") if ".venv" not in p.parts
                 and re.search(r"^\s*(from|import)\s+src(\.|\s|$)", p.read_text(), re.M)]
    assert offenders == []

@pytest.mark.parametrize("q,p,pq,expected", [(1500, 15000, 1000, 22500), (333, 4500, 1000, 1499),
                                             (1, 1, 2, 1), (2, 5000, 1, 10000)])
def test_price_matches_backend_cases(q, p, pq, expected) -> None:
    assert price_for_base_quantity(base_quantity=q, price_paise=p, priced_base_quantity=pq) == expected
```

Before you move `store/backend/tests/test_money*.py` cases into the parity test, check those cases against the backend function.

- [ ] **Step 2:** Do the moves, the import rewrite and the dependency split. Run `uv lock` in both projects.
- [ ] **Step 3:** In `bot/`, run `uv sync && uv run pytest`. Expected: all the moved agent tests and the 2 new tests pass.
- [ ] **Step 4:** In `backend/`, run `grep -rn "langgraph\|langchain\|src.agent" src tests scripts`. Expected: no output. Then run the backend suite in 4 chunks. Expected: 0 failures.
- [ ] **Step 5:** Run ruff and mypy in both projects. Expected: clean.
- [ ] **Step 6:** Write `bot/README.md` (how to create the databases, the env vars, how to run). Commit: `refactor(bot): move the ordering agent into its own bot/ project`.

---

### Task 2: Bot database

**Files:**
- Create: `bot/alembic.ini`, `bot/alembic/env.py`, `bot/alembic/versions/0001_conversations.py`, `bot/src/maneeo_bot/db.py`, `bot/src/maneeo_bot/models.py`, `bot/src/maneeo_bot/conversations.py`, `bot/tests/conftest.py`
- Test: `bot/tests/test_conversations.py`

**Interfaces:**
- Produces:
  - The models from spec §7, with the exact index names: `uq_chat_messages_outbox_event`, `uq_chat_messages_whatsapp_id`, `ix_chat_messages_pending`, `ix_chat_messages_conversation_created`.
  - `IDLE_RESET = timedelta(hours=24)`
  - `thread_id(conv: Conversation) -> str`, which returns `f"{store_id}:{phone}:{thread_seq}"`.
  - `touch(db, *, store_id, phone, now) -> Conversation`: insert, or lock the existing row `FOR UPDATE`. If `now - last_message_at > IDLE_RESET`, `thread_seq += 1`. It always sets `last_message_at = now`.
  - `start_new_thread(db, conv) -> None`: `thread_seq += 1`.
  - `record_in(db, conv, msg: Incoming) -> None`
  - `record_out(db, conv, msgs: list[Outgoing], *, status: Literal["pending","sent"], outbox_event_id: int | None = None) -> bool`: returns False when the outbox id already exists, using `INSERT … ON CONFLICT DO NOTHING` on `uq_chat_messages_outbox_event`.
  - `take_pending(db, *, store_id, phone) -> list[Outgoing]`: selects `pending` rows in `created_at` order, marks them `sent`, and returns them decoded.
- `conftest.py` creates `maneeo_bot_test` if missing, runs `alembic upgrade head` once per session, and truncates the tables between tests.
- Phones are stored normalised. `maneeo_bot.phones.normalize(phone) -> str` is the same rule as the backend's `normalize_phone_number` (a 10-digit number becomes `+91…`, then E.164 is checked). Add a parity test with the backend's cases.

- [ ] **Step 1: Write the failing tests**

```python
async def test_touch_keeps_the_thread_within_24h_and_starts_a_new_one_after(db) -> None:
    t0 = datetime(2026, 11, 4, 10, tzinfo=UTC)
    c = await touch(db, store_id=S, phone="+919800000001", now=t0)
    assert thread_id(c).endswith(":1")
    c = await touch(db, store_id=S, phone="+919800000001", now=t0 + timedelta(hours=23))
    assert thread_id(c).endswith(":1")
    c = await touch(db, store_id=S, phone="+919800000001", now=t0 + timedelta(hours=47, minutes=1))
    assert thread_id(c).endswith(":2")

async def test_outbox_event_is_recorded_once(db) -> None:
    # record_out(..., outbox_event_id=7) → True; again → False; one row

async def test_take_pending_returns_in_order_and_marks_sent(db) -> None:
    # two pending messages → take_pending returns both in order; a second call returns []
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Add a `maneeo_bot_test`/`maneeo_bot` creation note to `bot/README.md`. Do not change the backend's `docker-compose.yml`, because its init script runs only on a fresh volume.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot): own database for conversations and chat messages`.

---

### Task 3: Backend client

**Files:**
- Create: `bot/src/maneeo_bot/api_types.py`, `bot/src/maneeo_bot/client.py`
- Test: `bot/tests/test_client.py`

**Interfaces:**
- Produces, in `api_types.py`:
  - Pydantic models with exactly the backend's field names (spec §6): `BotStore`, `BotOption`, `BotProduct`, `BotCatalogue`, `BotCustomer`, `BotOrderLine`, `BotOrder`, `PlaceLine`, `PlaceOrder`, `OutboxEvent`.
  - The protocol the graph uses:
    ```python
    class OrderApi(Protocol):
        async def place_order(self, order: PlaceOrder, idempotency_key: uuid.UUID) -> BotOrder: ...
        async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]: ...
    ```
- Produces, in `client.py`:
  - `class ManeeoClient(OrderApi)`, built as `ManeeoClient(base_url: str, key: str, *, transport: httpx.AsyncBaseTransport | None = None)`. Its methods:
    - `store() -> BotStore`
    - `catalogue() -> BotCatalogue`: cached. It sends `If-None-Match`, and a 304 returns the cached copy.
    - `customer(phone) -> BotCustomer`
    - `place_order(...)`
    - `customer_orders(...)`
    - `order(order_id) -> BotOrder`
    - `outbox(limit=50) -> list[OutboxEvent]`
    - `ack(ids: list[int]) -> int`
    - `aclose()`
  - `BotApiError(Exception)` with `code: str`, `status: int`, `details: dict`. It is raised for any error response, using the backend's error body.
  - `OrderTotalChanged(BotApiError)` with `total_paise: int` and `lines: list[dict]`.
  - `BackendUnavailable(Exception)`, raised after the retries for connection errors and 5xx.
- Timeout 5 s.
- GETs retry twice on connection errors and 5xx, with a 0.2 s then 0.5 s backoff.
- `place_order` retries the same way with the same `Idempotency-Key`.
- `ack` does not retry. The next poll re-reads the events.
- `X-Bot-Key` is set on every request. The key never appears in an exception message or a log.

- [ ] **Step 1: Write the failing tests** (`httpx.MockTransport`)

```python
async def test_catalogue_uses_etag_cache() -> None:
    # first call → 200 with ETag "c1-s1"; second → handler sees If-None-Match "c1-s1", returns 304 → same object

async def test_place_retries_with_the_same_idempotency_key() -> None:
    # handler: 503 once, then 201 → one BotOrder; both requests carried the same Idempotency-Key

async def test_total_changed_is_typed() -> None:
    # 409 {"code": "order_total_changed", "details": {"total_paise": 22500, "lines": [...]}} → OrderTotalChanged(22500)

async def test_errors_never_contain_the_key() -> None:
    # 401 invalid_bot_key → BotApiError; KEY not in str(err) and not in repr(err)

async def test_connection_failure_raises_backend_unavailable() -> None:
    # transport raises httpx.ConnectError every time → BackendUnavailable after 3 attempts
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot): HTTP client for the backend bot API`.

---

### Task 4: Available stock in the catalogue view, and capping

**Files:**
- Create: `bot/src/maneeo_bot/catalogue.py`
- Modify: `bot/src/maneeo_bot/agent/catalog_view.py`, `bot/src/maneeo_bot/agent/graph.py` (`_add` / `_change`), `bot/src/maneeo_bot/agent/presenters.py`
- Test: `bot/tests/test_catalogue_view.py`, `bot/tests/test_agent_conversation.py` (new cases)

**Interfaces:**
- Produces:
  - `ProductView` gains a trailing field `available_base_quantity: int | None = None`. `None` means unlimited, which keeps the playground and the existing tests unchanged.
  - `to_product_views(cat: BotCatalogue) -> list[ProductView]`, with `in_stock = available_base_quantity > 0`.
  - `presenters.capped(product, available_base_quantity) -> Buttons`, with body `f"{name} sirf {amount} available hai"` and buttons `cap_ok` ("{amount} le lo", truncated to 20 characters) and `skip` ("Skip").
- When adding a line, or changing one to a larger amount, the line's total base quantity is checked. If it would exceed `available_base_quantity`:
  - For measured options, the cap is the available amount.
  - For fixed options, the cap is the most whole packs that fit. If no whole pack fits, it is treated as out of stock.
  - `cap_ok` adds the capped amount, and `skip` drops the item.

- [ ] **Step 1: Write the failing tests**

```python
def test_to_product_views_maps_available_and_in_stock() -> None:
    # product with available 0 → in_stock False; 2500 → True and available_base_quantity 2500

async def test_amount_above_available_is_capped_for_loose() -> None:
    # SUGAR available 2000; "5 kg sugar" → Buttons body "Sugar sirf 2 kg available hai"; tap cap_ok → cart line 2000 g

async def test_packs_are_capped_to_whole_packs() -> None:
    # RICE 1 kg packs, available 2500; "4 packet basmati 1 kg" → capped to 2 packs

async def test_skip_drops_the_item() -> None:
    # tap skip → cart unchanged, next queued item continues
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite. Expected: PASS. The existing conversation tests must not change.
- [ ] **Step 5:** Commit: `feat(bot): cap amounts to available stock`.

---

### Task 5: Order step (pickup/delivery, address, summary, place)

**Files:**
- Modify: `bot/src/maneeo_bot/agent/graph.py`, `bot/src/maneeo_bot/agent/presenters.py`
- Create: `bot/tests/fake_api.py`
- Test: `bot/tests/test_agent_order_step.py`

**Interfaces:**
- Consumes: `OrderApi`, `PlaceOrder`, `BotOrder` and `OrderTotalChanged` (Task 3).
- `AgentContext` gains:
  - `phone: str = ""`
  - `orders: OrderApi | None = None`
  - `last_delivery_address: str | None = None`
  - `conversation_id: uuid.UUID | None = None`
- `AgentState` gains:
  - `fulfilment: str`
  - `address: str | None`
  - `place_key: str`
  - `expected_total: int`
- Graph nodes replacing `fulfilment`:
  - **`fulfilment`:** asks with Buttons `pickup` "Pickup" and `delivery` "Delivery".
  - **`address`:** only for delivery. It shows a Buttons `same_address` "Same address" when `last_delivery_address` is set. Otherwise, or on any text reply, the text (stripped, 1–500 characters) is the address.
  - **`summary`:**
    1. Re-prices every cart line from `runtime.context.catalogue` with `price_for_base_quantity`.
    2. A line whose product or option is gone, or whose product is out of stock, is removed, and the bot says `"{name} abhi available nahi hai"` and goes to `cart_view`.
    3. Otherwise it stores `place_key = str(uuid.uuid4())` and `expected_total`, and goes to `confirm`.
    4. **It does not interrupt.**
  - **`confirm`:** shows the summary: the lines, changed prices as `"₹old → ₹new"`, the total, Pickup or the Delivery address, and "Cash on delivery". Buttons are `confirm` "Confirm" and `change` "Change". `change` goes to `cart_view`. `confirm` calls `orders.place_order(PlaceOrder(...), uuid.UUID(state["place_key"]))`. Then:
    - On success it goes to `placed`.
    - On `OrderTotalChanged` it updates the cart prices from `err.lines`, sets `expected_total = err.total_paise`, says `"Kuch daam badal gaye hain."` and shows the summary again in this node, keeping the same `place_key`.
    - On `BackendUnavailable` it says `"Abhi system mein dikkat hai, thodi der baad try karein"` and asks again.
  - **`placed`:** emits `Text(f"Order #{number} placed. Shop confirm karegi.")` → END.
- `PlaceOrder.customer_name` is `runtime.context.customer_name` (None for a first-time customer).
- `tests/fake_api.py`: `FakeOrderApi`, which records calls, returns one `BotOrder` per distinct key (replays return the same one), and can be told to raise `OrderTotalChanged` once.

- [ ] **Step 1: Write the failing tests** (the `Chat` helper from `test_agent_conversation.py`, given a `FakeOrderApi`)

```python
async def test_pickup_order_is_placed_after_confirm() -> None:
    # cart 1 Tata Salt → place_order → pickup → summary shows "Pickup" and "Cash on delivery" → confirm
    # → api.calls has one PlaceOrder(fulfilment="pickup", expected_total_paise=2800); reply "Order #1 placed. Shop confirm karegi."

async def test_delivery_offers_the_last_address() -> None:
    # last_delivery_address "Flat 2" → Buttons with same_address; tap → summary contains "Flat 2"

async def test_delivery_takes_a_typed_address() -> None:
    # no last address → typed "B-12, Sector 5" → summary contains it

async def test_confirm_twice_places_once() -> None:
    # send confirm, then resend confirm on the same thread → one distinct idempotency key in api.calls

async def test_changed_total_shows_new_summary_then_places() -> None:
    # api raises OrderTotalChanged(total 3000, salt line 3000) once → reply has "Kuch daam badal gaye hain." and "₹30"
    # confirm → second call expected_total_paise == 3000 and the same idempotency key

async def test_out_of_stock_line_goes_back_to_cart() -> None:
    # catalogue changed so salt in_stock False before place_order → "Tata Salt abhi available nahi hai" + cart view

async def test_change_goes_back_to_cart() -> None:
    # at summary tap change → cart view buttons
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot): pickup/delivery, summary and placing the order`.

---

### Task 6: Track order and Past orders

**Files:**
- Modify: `bot/src/maneeo_bot/agent/graph.py` (`greet`), `bot/src/maneeo_bot/agent/presenters.py`
- Test: `bot/tests/test_agent_order_step.py` (new cases)

**Interfaces:**
- Produces: `presenters.order_status_list(orders: list[BotOrder], *, past: bool) -> Text`. Each line is `#{number} · {status label} · ₹{total}`. The status labels:

  | Status | Label |
  |---|---|
  | `placed` | "Shop confirm karegi" |
  | `accepted` | "Confirm ho gaya" |
  | `packed` | "Pack ho gaya" |
  | `out_for_delivery` | "Raste mein hai" |
  | `ready_for_pickup` | "Pickup ke liye ready" |
  | `completed` | "Mil gaya" |

  The total is the bill total when there is one, otherwise the placed total.
- An empty list says `"Koi open order nahi hai."` (or `"Abhi tak koi order nahi."` for past).
- `greet` handles `track_order` and `past_orders` by calling `orders.customer_orders(phone, "open"|"past")`, then shows the greeting again. When `orders` is None, it keeps today's "coming soon" text.

- [ ] **Step 1: Write the failing tests**

```python
async def test_track_order_lists_open_orders() -> None:
    # fake returns #3 placed and #4 packed → text has "#3 · Shop confirm karegi" and "#4 · Pack ho gaya"; then the greeting again

async def test_past_orders_empty() -> None:
    # fake returns [] → "Abhi tak koi order nahi."
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot): track order and past orders`.

---

### Task 7: Service and inbound API

**Files:**
- Create: `bot/src/maneeo_bot/service.py`, `bot/src/maneeo_bot/app.py`
- Modify: `bot/src/maneeo_bot/agent/runner.py` (takes a seed cart, see Task 8)
- Test: `bot/tests/test_service.py`, `bot/tests/test_app.py`

**Interfaces:**
- Produces:
  - `StoreRegistry`, built by `await StoreRegistry.from_keys(keys: list[str], base_url, transport=None)`. It calls `store()` once per key. Its methods are `client(store_id) -> ManeeoClient` (raises `UnknownStore`), `store_name(store_id) -> str` and `store_ids() -> list[uuid.UUID]`.
  - `BotService(registry, runner: AgentRunner, sessionmaker, understand, clock=utc_now)` with `async handle(store_id, phone, msg: Incoming) -> list[Outgoing]`. In one bot-database transaction it runs:
    1. `touch`
    2. `record_in`
    3. Fetch `catalogue()` and `customer(phone)`.
    4. Run the graph with `thread_id(conv)` and an `AgentContext` (catalogue views, the customer's name and last address, phone, the client as `orders`, `conversation_id=conv.id`).
    5. `record_out(status="sent")`
    6. Commit.

    If the backend is unavailable before the graph runs, it records the incoming message and replies `Text("Abhi system mein dikkat hai, thodi der baad try karein")`.
  - `app.py`: `create_app(settings | None = None) -> FastAPI`. Its lifespan:
    - builds the registry from `MANEEO_BOT_KEYS`
    - opens `AsyncPostgresSaver` on `BOT_DATABASE_URL` with the `+psycopg` driver part removed (plain `postgresql://`) and calls `setup()`
    - builds the runner
    - starts the poller (Task 8)

    It closes everything on shutdown. It runs with `uvicorn maneeo_bot.app:create_app --factory --host 127.0.0.1 --port 8090`.
  - The routes:
    - `POST /messages` with body `{store_id, phone, kind, text="", id=""}` → `{replies: [encode(m) ...]}`. Auth is `Authorization: Bearer` compared with `secrets.compare_digest` against `BOT_INBOUND_TOKEN`. A missing or wrong token → 401. An unknown store → 404. A bad phone → 422.
    - `GET /pending?store_id&phone` → `{messages: [...]}`, with the same auth.
    - `GET /health` → `{"ok": true}`, with no auth.

- [ ] **Step 1: Write the failing tests** (the registry is built on an `httpx.MockTransport` fake backend in `tests/fake_backend.py`; the runner uses `InMemorySaver` in tests)

```python
async def test_message_is_answered_and_both_directions_are_stored() -> None:
    # POST "hi" → greeting Buttons; chat_messages has one "in" and one "out" (sent) row for the conversation

async def test_wrong_or_missing_token_is_401_and_unknown_store_404() -> None:

async def test_backend_down_gets_a_sorry_and_the_message_is_kept() -> None:
    # fake backend raises ConnectError → reply text "Abhi system mein dikkat hai, thodi der baad try karein"; the "in" row exists

async def test_after_24h_the_conversation_starts_fresh() -> None:
    # add salt to cart; clock + 25 h; send "hi" → greeting (not the cart), thread id ends ":2"
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot): bot service with stored conversations and inbound API`.

---

### Task 8: Outbox poller, status messages and returned orders

**Files:**
- Create: `bot/src/maneeo_bot/status_messages.py`, `bot/src/maneeo_bot/poller.py`
- Modify: `bot/src/maneeo_bot/agent/runner.py`, `bot/src/maneeo_bot/agent/graph.py` (`start`, `show_cart`), `bot/src/maneeo_bot/models.py` plus a migration `0002_seed_cart.py` (adds `conversations.seed_cart jsonb null`)
- Test: `bot/tests/test_status_messages.py`, `bot/tests/test_poller.py`

**Interfaces:**
- Produces:
  - `render(event: OutboxEvent) -> list[Outgoing]`. `to_status` maps to text:

    | Status | Message |
    |---|---|
    | accepted | "Order #N confirm ho gaya." |
    | declined | "Order #N shop nahi le payegi: {remark}" |
    | cancelled | "Order #N cancel ho gaya: {remark}" |
    | packed | "Order #N pack ho gaya. Total ₹X." Lines whose `packed_base_quantity` ≠ `base_quantity` are listed as "{name}: {ordered} → {packed}". |
    | out_for_delivery | "Order #N raste mein hai. ₹X cash/UPI ready rakhein." |
    | ready_for_pickup | "Order #N ready hai, shop se le lijiye. ₹X." |
    | completed | "Order #N ke liye shukriya!" |

    `returned` is handled by the poller.
  - `Poller(registry, sessionmaker, runner, interval)` with `async run_once() -> int` (returns the number of events handled) and `async run_forever()`. `run_forever` catches and logs every exception per store and per tick, and never re-raises.
  - For each event of each store, in one bot-database transaction:
    1. `touch` the conversation, without changing the reset rule.
    2. `record_out(status="pending", outbox_event_id=event.id)`.
    3. For `returned`: set `seed_cart` to the order's lines rebuilt as cart lines from the current catalogue (unknown products are dropped), call `start_new_thread`, and make the message `Text("Order #N wapas aa gaya. Kya badalna hai?")` plus `cart_view(seed lines)`.

    After the commit, `client.ack([ids])`.
  - The runner seeds a fresh thread when `seed_cart` is set: the initial state's `cart = seed_cart`. `start` then sends a reply opening (`place_order` / `add_more`) straight to `show_cart`, which uses that opening as its first reply instead of asking. `seed_cart` is cleared once used.

- [ ] **Step 1: Write the failing tests**

```python
def test_packed_message_lists_short_lines() -> None:
    # sugar ordered 1500 packed 1200, total 18000 → "Order #3 pack ho gaya. Total ₹180." and "Sugar: 1.5 kg → 1.2 kg"

async def test_events_become_pending_messages_and_are_acked() -> None:
    # fake backend outbox [accepted #1] → run_once == 1; take_pending → "Order #1 confirm ho gaya."; fake saw ack [id]

async def test_same_event_twice_gives_one_message() -> None:
    # fake keeps returning the event (ack lost) → two run_once → one chat message

async def test_poller_survives_a_backend_error() -> None:
    # outbox raises 503 for store A, store B works → run_once returns B's count; no exception

async def test_returned_order_reloads_the_cart() -> None:
    # returned event with salt x2 → pending message has the cart view; customer taps place_order
    # → next reply is the Pickup/Delivery question; the cart holds 2 x Tata Salt at today's price
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement and start `run_forever` in the app's lifespan.
- [ ] **Step 4:** Run the whole bot suite. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot): deliver order status messages and reload returned orders`.

---

### Task 9: Playground and end-to-end check

**Files:**
- Modify: `bot/scripts/agent_playground/__main__.py`, `bot/scripts/agent_playground/index.html`, `bot/README.md`

**Interfaces:**
- The playground keeps its offline mode: `catalogue.json`, `InMemorySaver`, with a `FakeOrderApi` (from a module under `bot/scripts/`, not `tests/`) so the order step works offline.
- `--live` turns on live mode:
  - The playground proxies to the bot service (`BOT_URL`, `BOT_INBOUND_TOKEN`, `--store-id`).
  - It polls `GET /pending` every 3 s, to show status messages.

- [ ] **Step 1:** Run the backend (`uv run uvicorn src.main:app`) and create a bot key as the owner via `POST /api/v1/bot-keys`. Put it in `bot/.env` as `MANEEO_BOT_KEYS` without printing it. Start the bot service, then the playground with `--live`.
- [ ] **Step 2:** Manual end-to-end check. Write the result of each item in the commit message:
  1. Place a pickup order in the playground.
  2. `GET /api/v1/orders` as staff shows it.
  3. Accept it via the staff API, and within 10 s the playground shows "Order #N confirm ho gaya."
  4. Pack, then return it, and the cart reloads.
- [ ] **Step 3:** Run the whole bot suite, ruff and mypy, and the backend suite in 4 chunks. Expected: clean and 0 failures.
- [ ] **Step 4:** Run `graphify update .` from the repo root. Commit: `feat(bot): live playground against a real store`.
