# Bot Into Backend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Run the WhatsApp ordering bot inside the backend FastAPI app, so the agent reaches retail data through an in-process `RetailPort` adapter instead of HTTP and bot keys.

**Architecture:** The bot runtime code moves from `bot/src/maneeo_bot/` to `store/backend/src/bot/`. The agent depends only on `src/bot/retail/port.py`. `LocalRetailAdapter` implements that port with backend services, using its own short DB session per call. The poller and WhatsApp sender loops start in the backend lifespan when `BOT_ENABLED=true`. Afterwards, `/api/v1/bot/*`, bot keys, `ManeeoClient`, the bot database and the `bot/` project are deleted.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy async + Alembic, PostgreSQL, LangGraph 1.2 + `langgraph-checkpoint-postgres` 3.2, pytest (asyncio auto mode), uv.

**Spec:** `docs/superpowers/specs/2026-11-21-bot-into-backend-design.md`

## Global Constraints

- Work on branch `feat/bot-into-backend`, created from `main`.
- Backend venv is Python 3.13 (`store/backend/.venv`). Bot code must run on 3.13; it was last run on 3.14.
- Always run Python with `PYTHONPATH` unset: ROS on this machine pollutes it.
- Single-test command, referred to below as `PT`:
  `cd backend && env -u PYTHONPATH DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 .venv/bin/pytest -p asyncio -p anyio`
- Full gate (end of every task): `bash store/backend/scripts/run_tests.sh -q`. Check free RAM/swap first (AGENTS.md) and never run two heavy jobs at once. The `mypy` step already fails on `main` (46 errors). The rule is **no new mypy errors in `src/`**, and new or moved test files type-check clean. If mypy stops the script, run the pytest step on its own with the full-gate env.
- Pinned dependency versions (from `bot/uv.lock`): `langgraph==1.2.20`, `langgraph-checkpoint-postgres==3.2.0`, `langchain-anthropic==1.7.10`, `langchain-sarvam==0.1.2`. `langchain-core` and `anthropic` are unpinned: the paid LLM tests behaved the same on 1.8.4 and 2.12.0 as on the old 1.7.6 and 2.5.0. `httpx>=0.28.0` moves to main dependencies.
- The bot placement idempotency scope stays exactly the same: `scope_type="bot_order"`, `route_template="/api/v1/bot/orders"`, `canonical_request_hash(path_params={}, body=payload.model_dump(mode="json"))`.
- Customer-facing copy (Hinglish strings in the graph, presenters, status messages, `BACKEND_DOWN`) does not change.
- Modules under `src/bot/agent/` must not import `src.orders`, `src.catalog`, `src.customers`, `src.billing`, `src.inventory` or `sqlalchemy`.
- After code changes in each task, run `graphify update .` from the repo root (AGENTS.md).
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **A store id in `WHATSAPP_NUMBERS` that isn't in `stores`.** Expect startup to fail with an error naming that store id, not silently drop that store's messages. Covered in Task 6: `test_registry_rejects_unknown_store`.
2. **Database down during a customer turn.** Expect the customer to get `BACKEND_DOWN` and the turn to be recorded, with no 500 and no stack trace sent to Meta. Covered in Task 3 (`test_operational_error_becomes_unavailable`) and Task 6 (`test_backend_down_reply_is_recorded`).
3. **Two instances polling the same outbox event before either acks.** Expect exactly one chat row and one thread reset for a returned order. Covered in Task 6: `test_same_event_twice_materialises_once`.
4. **`BOT_ENABLED=false` (retail-only tests, migration job).** Expect the backend to boot without creating LangGraph tables, the webhook POST to return 503, and the dev routes to return 503. Covered in Task 7: `test_bot_disabled_webhook_is_503`.
5. **A webhook sender phone that fails E.164 normalisation.** Now raises `ValidationException`, not `InvalidPhone`. Expect the message to be skipped, with a 200 to Meta and no crash. Covered in Task 7: `test_webhook_skips_invalid_phone`.

---

### Task 1: Move the retail-side bot modules into `src/bot/retail/`

A pure move: no behaviour change, and the existing `tests/test_bot_*.py` stay green.

**Files:**
- Delete stale dirs first: `store/backend/src/bot/agent/`, `store/backend/src/bot/whatsapp/` (untracked, only `__pycache__`); also `store/backend/tests/bot/` if it is untracked.
- Create: `store/backend/src/bot/__init__.py`, `store/backend/src/bot/retail/__init__.py`
- Move (`git mv`): `src/bot_api/catalogue.py` → `src/bot/retail/catalogue.py`; `views.py` → `retail/views.py`; `schemas.py` → `retail/schemas.py`; `outbox.py` → `retail/outbox.py`
- Split: `BotOutboxEvent` goes from `src/bot_api/models.py` to a new `src/bot/retail/models.py`; `BotKey` stays in `src/bot_api/models.py` for now.
- Modify imports: `src/bot_api/router.py`, `src/bot_api/keys.py`, `src/bot_api/keys_router.py`, `src/orders/notifications.py`, `store/backend/alembic/env.py` (also import `src.bot.retail.models`), any `tests/test_bot_*.py` importing moved modules.

**Interfaces:**
- Produces: `src.bot.retail.schemas` (`BotStore`, `BotCatalogue`, `BotProduct`, `BotOption`, `BotCustomer`, `BotOrder`, `BotOrderLine`, `BotOrderList`, `BotOutboxItem`, `BotPlaceOrderRequest`, bot-key schemas still here until Task 8); `src.bot.retail.catalogue.load_bot_catalogue(db, store_id) -> BotCatalogue`, `load_revisions(db, store_id) -> tuple[int, int]`; `src.bot.retail.views.load_customer`, `bill_totals`, `to_bot_order`; `src.bot.retail.outbox.write_status_event`, `pending_events`, `ack_events`; `src.bot.retail.models.BotOutboxEvent`.

- [ ] **Step 1: Create branch `feat/bot-into-backend` from `main`, delete the stale untracked dirs, make the moves and fix imports.**
- [ ] **Step 2: Check that nothing imports the old paths.** Run `grep -rn "bot_api\.\(catalogue\|views\|schemas\|outbox\)" store/backend/src store/backend/tests store/backend/alembic`. Expected: no output.
- [ ] **Step 3: Check that the migration sees no drift.** Run `cd backend && env -u PYTHONPATH DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/alembic check`. Expected: `No new upgrade operations detected.`
- [ ] **Step 4: Run** `PT tests/test_bot_place.py tests/test_bot_orders.py tests/test_bot_outbox.py tests/test_bot_catalogue.py tests/test_orders_actions.py -q`. Expected: all pass.
- [ ] **Step 5: Commit** `refactor(bot): move retail bot views, schemas and outbox under src/bot/retail`.

### Task 2: Placement service

**Files:**
- Create: `store/backend/src/bot/retail/placement.py`
- Modify: `store/backend/src/bot_api/router.py` (`place_bot_order` route becomes a thin wrapper)
- Test: `store/backend/tests/bot/retail/test_placement.py` (+ `store/backend/tests/bot/__init__.py`, `store/backend/tests/bot/retail/__init__.py`)

**Interfaces:**
- Consumes: Task 1 modules.
- Produces:
  ```python
  @dataclass(frozen=True)
  class Placed:
      order: BotOrder
      order_id: uuid.UUID
      created_now: bool   # False on an idempotent replay
      response_code: int | None = None  # Stored HTTP replay status for the legacy route
      response_body: str | None = None  # Stored HTTP replay body for the legacy route

  async def place_bot_order(
      db: AsyncSession, *, store_id: uuid.UUID,
      payload: BotPlaceOrderRequest, idempotency_key: uuid.UUID,
  ) -> Placed
  ```
  This flushes, completes the claim and **commits**. It raises `OrderTotalChangedException` (details `total_paise`, `lines` with `product_id`, `selling_option_id`, `unit_price_paise`, `priced_base_quantity`, `line_total_paise`) before completing the claim; the caller rolls back. It also raises any other `AppException` from `OrderService.place` unchanged. It does **not** push; callers push only when `created_now`.

- [ ] **Step 1: Write the failing tests.** Seed a store and product with `tests.orders_flow.api/store/sugar` (sugar: `quantity=1500` costs `22500` paise). Use a payload built like `tests/bot/retail/helpers.py::place_body`, but as a `BotPlaceOrderRequest`.
  ```python
  async def test_place_creates_order_then_replay_returns_it():
      placed = await place(...)            # session per call, via async_session_factory
      assert placed.created_now and placed.order.status == "placed" and placed.order.number == 1
      again = await place(..., same key, same payload)
      assert not again.created_now and again.order_id == placed.order_id
      assert await order_count(store_id) == 1

  async def test_changed_total_keeps_nothing_and_key_is_reusable():
      with pytest.raises(OrderTotalChangedException) as err:
          await place(..., expected_total_paise=1)   # caller rolls back
      assert err.value.details["total_paise"] == 22500
      assert await order_count(store_id) == 0
      ok = await place(..., same key, expected_total_paise=22500)
      assert ok.created_now

  async def test_same_key_different_body_conflicts():
      # second call with same key and quantity=1000 raises the same AppException code
      # that tests/test_bot_place.py::test_same_key_different_body_conflicts asserts today
  ```
- [ ] **Step 2: Run** `PT tests/bot/retail/test_placement.py -v`. Expected: FAIL (`ModuleNotFoundError: src.bot.retail.placement`).
- [ ] **Step 3: Implement `place_bot_order`.** Lift the body of the current route. For a replay, `BotOrder.model_validate_json(claim.response_body)`, and set `order_id` from it. Then make the route call it and add `notify_new_order` as a background task when `created_now`; replays still return the stored status code and body.
- [ ] **Step 4: Run** `PT tests/bot/retail/test_placement.py tests/test_bot_place.py tests/test_new_order_push.py -q`. Expected: all pass.
- [ ] **Step 5: Commit** `refactor(bot): extract bot order placement into a service`.

### Task 3: `RetailPort` and `LocalRetailAdapter`

**Files:**
- Create: `store/backend/src/bot/retail/port.py`, `store/backend/src/bot/retail/local.py`
- Test: `store/backend/tests/bot/retail/test_local_adapter.py`

**Interfaces:**
- Consumes: Task 1 and 2.
- Produces (`port.py`):
  ```python
  class RetailUnavailable(Exception): ...
  class RetailRefused(Exception):
      def __init__(self, *, code: str, details: dict[str, Any] | None = None) -> None  # .code, .details
  class OrderTotalChanged(RetailRefused):
      def __init__(self, *, total_paise: int, lines: list[dict[str, Any]]) -> None    # code="order_total_changed"

  class RetailPort(Protocol):
      store_id: uuid.UUID
      async def store_name(self) -> str: ...
      async def catalogue(self) -> BotCatalogue: ...
      async def customer(self, phone: str) -> BotCustomer: ...
      async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]: ...
      async def place_order(self, order: BotPlaceOrderRequest, idempotency_key: uuid.UUID) -> BotOrder: ...
      async def outbox(self, limit: int = 50) -> list[BotOutboxItem]: ...
      async def ack(self, ids: list[int]) -> int: ...
  ```
  `local.py`: `LocalRetailAdapter(store_id: uuid.UUID, session_factory: async_sessionmaker[AsyncSession], push_sender: PushSender)`. Every method runs in its own `async with session_factory() as db` and commits or rolls back before returning. The catalogue is cached on `(catalog_revision, stock_revision)`. Errors are mapped in one helper: `OrderTotalChangedException` → `OrderTotalChanged`; other `AppException` → `RetailRefused(code, details)`; `sqlalchemy.exc.DBAPIError` (which covers `OperationalError`) and `TimeoutError` → `RetailUnavailable`. No retries. `place_order` pushes with `asyncio.create_task(notify_new_order(...))` only when `created_now`, keeping task references in a set and discarding them when done.

- [ ] **Step 1: Write the failing tests** (real test DB; seed via `tests.orders_flow`; `FakePushSender` from `tests/conftest.py`):
  - `test_catalogue_cached_until_revision_moves`: two calls give the same object (`is`); after `tests.orders_flow.set_stock(...)` the next call returns a new object with the new quantity.
  - `test_place_order_once_and_replay_pushes_once`: monkeypatch `src.bot.retail.local.notify_new_order` with an async recorder; place with the same key twice → same `id`; after `await adapter.drain()` the recorder was called exactly once, with that order id.
  - `test_total_changed_maps_and_key_reusable`: raises `OrderTotalChanged` with `.total_paise == 22500`, then the same key with the right total succeeds.
  - `test_refusal_maps_to_retail_refused`: an inactive product (`tests.orders_flow.deactivate`) raises `RetailRefused`, with `.code` equal to the code `tests/test_bot_place.py::test_place_errors_pass_through` asserts.
  - `test_customer_and_orders_scoped_to_store`: an order placed in store A is not returned by store B's adapter `customer_orders(phone, "open")`.
  - `test_outbox_and_ack`: accept an order (`tests.orders_flow.act`) → `outbox()` has one `accepted` event; `ack([id]) == 1`; `outbox() == []`; store B's `ack([id]) == 0`.
  - `test_operational_error_becomes_unavailable`: a `session_factory` whose session raises `sqlalchemy.exc.OperationalError("x", {}, Exception())` on `execute` makes `catalogue()` raise `RetailUnavailable`.
- [ ] **Step 2: Run** `PT tests/bot/retail/test_local_adapter.py -v`. Expected: FAIL (import error).
- [ ] **Step 3: Implement `port.py` and `local.py` to the interfaces above.**
- [ ] **Step 4: Run** `PT tests/bot/retail/ -q`. Expected: all pass.
- [ ] **Step 5: Commit** `feat(bot): add RetailPort and in-process LocalRetailAdapter`.

### Task 4: Dependencies, settings, and the agent core

Moves the pure agent code and its tests. Nothing is wired into the app yet.

**Files:**
- Modify: `store/backend/pyproject.toml` (deps from Global Constraints; `httpx` moves to main), `store/backend/uv.lock` (`uv lock`), `store/backend/src/shared/config.py`
- Move (`git mv`, then fix imports `maneeo_bot.` → `src.bot.`): all of `bot/src/maneeo_bot/agent/*.py` → `store/backend/src/bot/agent/`; `bot/src/maneeo_bot/catalogue.py` → `store/backend/src/bot/catalogue.py`; `status_messages.py` → `store/backend/src/bot/status_messages.py`
- Modify after move:
  - `agent/graph.py`: `OrderApi` becomes `RetailPort`; `PlaceOrder`/`PlaceLine` become `BotPlaceOrderRequest`/`BotPlaceOrderLine`, both defined in `src.bot.retail.schemas`. `BotPlaceOrderLine` is the bot's own copy of the order-line fields (not a re-export of `src.orders.schemas.PlaceOrderLine`); `placement.py` converts it. Re-exporting made importing the agent load `src.orders` and `src.customers`. `tests/bot/test_boundary.py::test_importing_the_agent_loads_no_retail_code` checks this in a fresh interpreter. (Changed after the Task 4 review.) The exceptions come from `src.bot.retail.port` (`BackendUnavailable`→`RetailUnavailable`, `BotApiError`→`RetailRefused`, `OrderTotalChanged` stays).
  - `agent/cart.py`: `price_for_base_quantity` comes from `src.shared.money`.
  - `agent/presenters.py`, `catalogue.py`, `status_messages.py`: types come from `src.bot.retail.schemas`.
  - `agent/llm_understand.py`: `get_settings` comes from `src.shared.config`.
- Move tests to `store/backend/tests/bot/`: every `bot/tests/test_agent_*.py`, `test_catalogue_view.py`, `test_status_messages.py`, `test_boundary.py`, `tests/agent_eval/`. Create `store/backend/tests/bot/fake_retail.py` (replaces `fake_api.py` and `fake_backend.py`) and `store/backend/tests/bot/conftest.py`.
- Move `bot/scripts/eval_agent_parse.py` to `store/backend/scripts/bot/` with the eval tests that import its scoring helpers.
- Delete: `bot/tests/test_money_parity.py`, `bot/tests/test_client.py`.

**Interfaces:**
- Consumes: `RetailPort`, `RetailUnavailable`, `RetailRefused`, `OrderTotalChanged` (Task 3); schemas (Task 1).
- Produces:
  - Settings fields with these defaults: `BOT_ENABLED: bool = False`, `BOT_INBOUND_TOKEN: SecretStr | None = None`, `BOT_POLL_SECONDS: float = 5.0 (gt=0)`, `AGENT_LLM_PROVIDER: Literal["sarvam","anthropic"] = "sarvam"`, `AGENT_PARSE_MODEL: str | None = None`, `AGENT_LLM_TIMEOUT_SECONDS: float = 10.0`, `AGENT_LLM_REQUESTS_PER_MINUTE: int = 30`, `AGENT_LLM_MAX_CONCURRENT: int = 2`, `AGENT_LLM_MAX_QUEUE_WAIT_SECONDS: float = 5.0`, `SARVAM_API_KEY: SecretStr | None = None`, `WHATSAPP_NUMBERS: str = ""`, `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN: SecretStr | None = None`, `WHATSAPP_GRAPH_VERSION: str = "v23.0"`, `WHATSAPP_SEND_SECONDS: float = 2.0`. The existing `ANTHROPIC_API_KEY` is reused.
  - `tests/bot/fake_retail.py::FakeRetail(store_id: uuid.UUID, name: str = "Sharma Store")` implements `RetailPort`. It keeps `FakeBackend`'s attributes (`products: list[dict]`, `add_product(name, price_paise, available=100000) -> dict`, `customer_data: dict`, `events: list[dict]`, `acked: list[int]`, `down: bool`) and `FakeOrderApi`'s (`calls`, `open_orders`, `past_orders`, `change_total_once(total, lines)`, `reject: RetailRefused | None`). It adds `placed: dict[uuid.UUID, BotOrder]` (renamed from `FakeOrderApi.orders`) and `outbox_fails: bool`. Reads `model_validate` the dicts. `down` raises `RetailUnavailable` on every method; `outbox_fails` raises `RetailUnavailable` from `outbox()`.
  - An autouse `_no_paid_llm` fixture patching `llm_configured` unless `RUN_LLM_TESTS=1`. (Before Task 7 it moved to `tests/conftest.py`, so it covers every test, and it patches both `src.bot.agent.llm_understand.llm_configured` and `src.bot.lifespan.llm_configured`. In `lifespan.py`, call `llm_configured` through its module-level name so the patch applies. `tests/test_no_paid_llm.py` guards it.)

- [ ] **Step 1: Add the dependencies and run `cd backend && uv lock && uv sync`.** Expected: lock resolves on Python 3.13.
- [ ] **Step 2: Write `test_bot_settings_defaults`** in `store/backend/tests/test_config_safety.py`: `Settings()` has `BOT_ENABLED is False`, `BOT_POLL_SECONDS == 5.0`, `WHATSAPP_GRAPH_VERSION == "v23.0"`. Run `PT tests/test_config_safety.py -k bot -v`. Expected: FAIL (attribute missing). Add the fields, rerun, and expect PASS.
- [ ] **Step 3: Move the agent code and tests and fix imports.** Rewrite `test_boundary.py` as `test_agent_imports_no_retail_code`: scan `src/bot/agent/*.py` for `^\s*(from|import)\s+(src\.(orders|catalog|customers|billing|inventory)|sqlalchemy)\b`, and assert the offender list is empty.
- [ ] **Step 4: Fix `test_an_item_typed_at_the_summary_goes_into_the_cart`** (`tests/bot/test_agent_typed_anytime.py`). Since `74d4180`, the flow asks "Order kis naam se rakhna hai? Apna naam bhejiye." before the summary when the customer has no name. Either give the test customer a name, or send a name reply before asserting `["confirm", "change"]`. Don't change the graph.
- [ ] **Step 5: Run** `PT tests/bot -q`. Expected: everything moved passes (about 380 tests), with the paid-LLM tests skipped.
- [ ] **Step 6: Lint/type the new code:** `cd backend && env -u PYTHONPATH .venv/bin/ruff format src/bot tests/bot && .venv/bin/ruff check src/bot tests/bot && .venv/bin/mypy src/bot tests/bot`. Expected: clean. Fix only what the move introduced.
- [ ] **Step 7: Commit** `feat(bot): move the agent core into the backend behind RetailPort`.

### Task 5: Bot tables and checkpoint exclusion

**Files:**
- Move: `bot/src/maneeo_bot/models.py` → `store/backend/src/bot/models.py`; `conversations.py` → `store/backend/src/bot/conversations.py`; `bot/tests/test_conversations.py` → `store/backend/tests/bot/test_conversations.py`
- Create: a backend Alembic revision with `down_revision = "d1e2f3a4b5c6"`, named `bot_conversations`
- Modify: `store/backend/alembic/env.py`, `store/backend/tests/conftest.py`

**Interfaces:**
- Produces:
  - `src.bot.models.BotConversation` (`__tablename__ = "bot_conversations"`) and `BotChatMessage` (`"bot_chat_messages"`), using the backend's `src.shared.models.Base`. Columns, checks and partial indexes are copied from `bot/alembic/versions/52c6b555bd41_conversations.py` and `7d1e5a9c3b20_chat_message_parse.py`, with names prefixed `bot_` (for example `uq_bot_conversations_store_phone`, `uq_bot_chat_messages_outbox_event`). There's a new FK `bot_conversations.store_id → stores.id ON DELETE CASCADE`.
  - `src.bot.conversations`: the same functions as before (`thread_id`, `touch`, `start_new_thread`, `already_seen`, `record_in`, `record_out`, `take_pending`), using `normalize_phone_number` from `src.shared.security`.
  - `alembic/env.py`: `include_object` returns False for tables `checkpoints`, `checkpoint_blobs`, `checkpoint_writes`, `checkpoint_migrations`, passed to both `context.configure` calls. It also imports `src.bot.models`.
  - `tests/conftest.py` `clean_database`: `bot_chat_messages, bot_conversations` are added to the TRUNCATE (stores CASCADE also reaches them through the FK; list them explicitly anyway).

- [ ] **Step 1: Move the files, point `test_conversations.py`'s `db` fixture at `async_session_factory`, and create stores for the `store_id`s it uses** (the FK needs them; use `tests.orders_flow.store`). Run `PT tests/bot/test_conversations.py -v`. Expected: FAIL (`relation "bot_conversations" does not exist`).
- [ ] **Step 2: Write the migration (create both tables and indexes; downgrade drops them), add `include_object`, and update the truncate list.**
- [ ] **Step 3: Run** `cd backend && env -u PYTHONPATH DATABASE_URL=...retail_db_test .venv/bin/alembic upgrade head && .venv/bin/alembic check`. Expected: `No new upgrade operations detected.`
- [ ] **Step 4: Prove the checkpoint tables don't count as drift.** In a Python shell, run `AsyncPostgresSaver.from_conn_string(<test url without +psycopg>)` then `setup()`, and run `alembic check` again. Expected: still no new operations.
- [ ] **Step 5: Run** `PT tests/bot/test_conversations.py -q`. Expected: PASS.
- [ ] **Step 6: Commit** `feat(bot): add bot conversation tables to the backend schema`.

### Task 6: Service, store registry and poller

**Files:**
- Move: `bot/src/maneeo_bot/service.py` → `store/backend/src/bot/service.py`; `poller.py` → `store/backend/src/bot/poller.py`; tests `test_service.py`, `test_poller.py` → `store/backend/tests/bot/`

**Interfaces:**
- Consumes: `RetailPort`, `LocalRetailAdapter` (Task 3); conversations (Task 5); agent (Task 4).
- Produces:
  - `StoreRegistry(stores: dict[uuid.UUID, tuple[str, RetailPort]])` with `port(store_id) -> RetailPort` (renamed from `client`), `store_name`, `store_ids`, and `async aclose()` (a no-op for local ports).
  - `@classmethod async def from_numbers(cls, store_ids: Iterable[uuid.UUID], session_factory, push_sender) -> StoreRegistry` loads the names in one `select(Store.id, Store.name).where(Store.id.in_(...))` and raises `UnknownStore("WHATSAPP_NUMBERS maps unknown store <id>")` for any id that is missing.
  - `BotService.handle` is unchanged except `except (RetailUnavailable, RetailRefused)` and `orders=port`.
  - `Poller` uses `port.outbox() / port.ack() / port.catalogue()`; `seed_from_order` and `returned_message` are unchanged.

- [ ] **Step 1: Port the tests to `FakeRetail` and `StoreRegistry({store_id: (name, fake)})`.** Add:
  - `test_registry_rejects_unknown_store` (real DB): `from_numbers([uuid4()], async_session_factory, FakePushSender())` raises `UnknownStore`, and the message contains the id.
  - `test_registry_loads_store_names` (real DB): `store_name(id)` equals the name of the store created with `tests.orders_flow.store`.
  - `test_backend_down_reply_is_recorded`: `fake.down = True`; `handle(...)` returns `[Text(BACKEND_DOWN)]`, and the conversation has one `in` row and one `out` row.
  - `test_same_event_twice_materialises_once`: put one `returned` event in `fake.events`, call `poller._handle(store_id, fake, event)` twice, then assert one `bot_chat_messages` row has that `outbox_event_id` and `thread_seq` went up by exactly 1.
- [ ] **Step 2: Run** `PT tests/bot/test_service.py tests/bot/test_poller.py -v`. Expected: FAIL (imports / `from_numbers` missing).
- [ ] **Step 3: Move and adapt `service.py` and `poller.py` to the interfaces above.**
- [ ] **Step 4: Fix `test_returned_order_reloads_the_cart`.** After the returned-order message and "place_order", the flow now asks for the customer's name first when it's unknown. Set `fake.customer["name"]` or answer the name prompt, then assert the pickup/delivery buttons and `"Tata Salt: 2 × 1 kg = ₹56"` as before.
- [ ] **Step 5: Run** `PT tests/bot -q`. Expected: all pass.
- [ ] **Step 6: Commit** `feat(bot): serve stores from WhatsApp numbers through local retail ports`.

### Task 7: Lifespan, routes and WhatsApp in the backend app

**Files:**
- Move: `bot/src/maneeo_bot/whatsapp/*.py` → `store/backend/src/bot/whatsapp/`; `bot/tests/test_whatsapp_webhook.py`, `test_app.py` → `store/backend/tests/bot/`
- Create: `store/backend/src/bot/lifespan.py`, `store/backend/src/bot/routes.py`
- Modify: `store/backend/src/main.py` (lifespan + include router)

**Interfaces:**
- Consumes: Tasks 3–6.
- Produces:
  - `src.bot.lifespan.llm_configured` (re-exported from `agent.llm_understand`, so the conftest patch target exists).
  - ```python
    @asynccontextmanager
    async def start_bot(
        app: FastAPI, settings: Settings, *,
        registry: StoreRegistry | None = None,       # test seam; default from_numbers(...)
        checkpointer: Any = None,                    # test seam; default AsyncPostgresSaver
        whatsapp_transport: httpx.AsyncBaseTransport | None = None,
    ) -> AsyncIterator[None]
    ```
    It sets `app.state.bot_service`, `app.state.bot_sessionmaker` (= `async_session_factory`) and `app.state.whatsapp_sender` (when configured). On shutdown, after cancelling the poller and sender, call `await registry.aclose()`: it calls `drain()` on every port (part of `RetailPort` since the Task 6 review), so new-order pushes can finish. It starts `Poller.run_forever()` and, when `WHATSAPP_NUMBERS` and `WHATSAPP_ACCESS_TOKEN` are both set, `WhatsAppSender.run_forever()`; on exit it cancels and awaits both and closes the checkpointer. The checkpointer URL is `settings.DATABASE_URL.replace("postgresql+psycopg://", "postgresql://", 1)`, and `setup()` runs on enter.
  - `src.bot.routes.bot_router(settings: Settings) -> APIRouter` includes `whatsapp_router(settings, numbers)` plus `POST /bot/messages` and `GET /bot/pending`. The request/response shapes and bearer check are the same as today's `/messages` and `/pending`. Each route returns 503 `{"detail": "bot disabled"}` when `app.state` has no `bot_service`. `except InvalidPhone` becomes `except ValidationException` in both the gateway and `/bot/messages`.
  - `main.py`: `app.include_router(bot_router(settings))`. Inside `lifespan`, `if settings.BOT_ENABLED: async with start_bot(app, settings): yield`, else `yield`.

- [ ] **Step 1: Port the tests.** Replace `create_app(settings, transport=…, checkpointer=…)` with a local helper: `FastAPI(lifespan=lambda a: start_bot(a, settings, registry=StoreRegistry({...FakeRetail}), checkpointer=InMemorySaver(), whatsapp_transport=…))`, plus `include_router(bot_router(settings))`. Route paths change from `/messages` and `/pending` to `/bot/messages` and `/bot/pending`. Add:
  - `test_bot_disabled_webhook_is_503`: `httpx.AsyncClient(transport=ASGITransport(src.main.app))` with default settings; a correctly signed POST to `/whatsapp/webhook` gives 503, and `POST /bot/messages` with a valid token gives 503.
  - `test_webhook_skips_invalid_phone`: a signed webhook whose `from` is `"12"` gives 200 and `service.handle` is never called (no `bot_conversations` rows).
- [ ] **Step 2: Run** `PT tests/bot/test_app.py tests/bot/test_whatsapp_webhook.py -v`. Expected: FAIL (imports).
- [ ] **Step 3: Implement `lifespan.py` and `routes.py`, move `whatsapp/`, wire `main.py`, and fix the import order in `test_whatsapp_webhook.py` (ruff I001).**
- [ ] **Step 4: Run** `PT tests/bot -q` and then the full gate. Expected: all bot tests pass; retail tests are unchanged.
- [ ] **Step 5: Smoke-test locally.** Set `BOT_ENABLED=true`, `BOT_INBOUND_TOKEN=dev`, `WHATSAPP_NUMBERS=<any>:<a local store uuid>` in `store/backend/.env`, run `uvicorn src.main:app`, then `curl -H "Authorization: Bearer dev" -d '{"store_id":"…","phone":"+919811100001","kind":"text","text":"hi"}' -H 'content-type: application/json' localhost:8000/bot/messages`. Expected: a JSON `replies` list holding the greeting.
- [ ] **Step 6: Commit** `feat(bot): run the bot webhook, poller and sender inside the backend`.

### Task 8: Remove the HTTP bot API and bot keys

**Files:**
- Delete: `store/backend/src/bot_api/` (`router.py`, `dependencies.py`, `keys.py`, `keys_router.py`, `models.py`, `__init__.py`), `store/backend/tests/test_bot_auth.py`, `test_bot_keys.py`, `test_bot_schema.py` (if it only covers `bot_keys`), `store/backend/tests/bot_flow.py`
- Modify: `store/backend/src/main.py` (drop both routers), `store/backend/src/shared/errors.py` (drop `BotKeyLimitException`, `BotKeyNotFoundException`, `BotKeyRequiredException`, `InvalidBotKeyException`), `store/backend/src/bot/retail/schemas.py` (drop `BotKeyInfo`, `BotKeyList`, `CreateBotKeyRequest`, `CreatedBotKey`, `BotOrderList`, `BotOutbox`, `BotOutboxAck`, `BotOutboxAckResponse`), `store/backend/alembic/env.py`
- Create: Alembic revision `drop_bot_keys` (`down_revision` = Task 5's revision). Upgrade drops `bot_keys`; downgrade recreates it with the original DDL from `b1c2d3e4f5a6_bot_api.py`.
- Rewrite into `store/backend/tests/bot/retail/`: `test_bot_catalogue.py` → `test_catalogue.py` (call `load_bot_catalogue` / `load_revisions` directly; keep the available, inactive, ordering and revision-change cases), `test_bot_orders.py` → `test_customer_views.py` (through `LocalRetailAdapter`; keep every case except the HTTP-only 404 and 422 ones, which become `RetailRefused` codes), `test_bot_outbox.py` → `test_outbox.py` (through the adapter), `test_bot_place.py` → merged into `test_placement.py` (`null_name_uses_the_phone_placeholder` and `place_errors_pass_through` move as adapter cases; `idempotency_key_required` is dropped as HTTP-only).

- [ ] **Step 1: Rewrite the four test files as above; run** `PT tests/bot/retail -q`. Expected: PASS (these only use modules that stay).
- [ ] **Step 2: Delete the old modules, tests and errors; add the migration; drop the routers.**
- [ ] **Step 3: Check that nothing still refers to them.** Run `grep -rn "bot_api\|X-Bot-Key\|BotKey\|bot_keys\|bot-keys" store/backend/src store/backend/tests store/backend/alembic/env.py app/lib`. Expected: matches only in Alembic history files.
- [ ] **Step 4: Full gate.** Expected: pytest passes; `alembic check` is clean; no new mypy errors in `src/`.
- [ ] **Step 5: Commit** `refactor(bot)!: remove the HTTP bot API and bot keys`.

### Task 9: Retire the `bot/` project

**Files:**
- Move: the remaining `bot/scripts/` files → `store/backend/scripts/bot/` (fix imports `maneeo_bot.` → `src.bot.`). The playground's live mode calls `/bot/messages` and `/bot/pending`. Its `fake_orders.py` must implement `RetailPort` itself and must not import from `tests/`, because the scripts ship separately from the tests.
- Merge: the Meta setup section of `bot/README.md` goes into `store/backend/README.md` under "WhatsApp bot", rewritten for `BOT_ENABLED` and the backend `.env`
- Delete: the rest of `bot/` (`src/`, `tests/`, `alembic/`, `alembic.ini`, `pyproject.toml`, `uv.lock`, `README.md`)
- Modify: `AGENTS.md` and any doc that tells you to run the bot as its own service

- [ ] **Step 1: Make sure every bot test now exists under `store/backend/tests/bot/`.** Run `comm -23 <(ls bot/tests | grep ^test_ | sort) <(ls store/backend/tests/bot | sort)`. Expected: only `test_client.py` and `test_money_parity.py`, which were deleted on purpose.
- [ ] **Step 2: Move the scripts, merge the docs, then `git rm -r bot`.**
- [ ] **Step 3: Check the playground.** Run `cd backend && env -u PYTHONPATH .venv/bin/python -m scripts.bot.agent_playground --help`. Expected: usage text, no import error.
- [ ] **Step 4: Drop the local bot databases** (they're throwaway dev data, per the spec): `docker exec maneeo-backend-db dropdb -U postgres maneeo_bot && docker exec maneeo-backend-db dropdb -U postgres maneeo_bot_test`.
- [ ] **Step 5: Full gate, then `graphify update .`.** Commit `chore(bot): retire the standalone bot project`.

### Task 10: Deploy configuration

**Files:**
- Modify: `backend/deploy/release.sh`, `backend/deploy/bootstrap.sh`, `backend/deploy/README.md`, `store/backend/src/shared/database.py`

**Interfaces:**
- **Done before Task 7:** `database.py` passes `pool_size=settings.DB_POOL_SIZE, max_overflow=settings.DB_MAX_OVERFLOW` (defaults 10 and 10), covered by `test_pool_settings_defaults` and `test_engine_uses_the_pool_settings`.
- `release.sh` service deploy adds `--min-instances=1 --no-cpu-throttling`, `--set-env-vars=BOT_ENABLED=true,WHATSAPP_NUMBERS=$WHATSAPP_NUMBERS`, and `--set-secrets` entries for `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN`, `BOT_INBOUND_TOKEN`, `SARVAM_API_KEY` (and `ANTHROPIC_API_KEY` if set). The migration job gets none of the bot env.
- `bootstrap.sh` creates those secrets (empty, to be filled in by hand) and grants the runtime service account access to them.

- [x] **Step 1: Pool settings.** Done before Task 7 (see above).
- [ ] **Step 2: Edit `release.sh` and `bootstrap.sh`; check them with** `bash -n backend/deploy/release.sh backend/deploy/bootstrap.sh`. Expected: no output.
- [ ] **Step 3: Measure memory.** Build the image (`docker build -t maneeo-backend backend`) and run it with `BOT_ENABLED=true` against the local DB. Record `docker stats --no-stream` at idle and after 5 `/bot/messages` turns. Note both numbers in `backend/deploy/README.md`. If the peak is above 800 MiB, change `--memory=1Gi` to `--memory=2Gi` in `release.sh`.
- [ ] **Step 4: Document the end-to-end check** in `backend/deploy/README.md`: point the Meta webhook at `https://<service>/whatsapp/webhook`, then with a test number go through the name step, order, cashier push, accept, the status message and the returned-order cart reload.
- [ ] **Step 5: Full gate; commit** `chore(deploy): run the bot in the backend Cloud Run service`.
