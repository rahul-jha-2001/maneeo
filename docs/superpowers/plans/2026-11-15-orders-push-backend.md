# Orders Push (Backend) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Order reads require `orders.read`, staff phones can register for push, and every new bot order sends an FCM push to the store's order managers.

**Architecture:** A new `store/backend/src/devices/` module owns the `device_push_tokens` table, the two token endpoints and the `PushSender` protocol (real sender: `firebase_admin.messaging`; tests: a fake). The bot place endpoint schedules the push as a FastAPI background task after it commits, so a push failure can never fail an order.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy 2 async + psycopg, Alembic, firebase-admin (already a dependency), pytest.

**Spec:** `docs/superpowers/specs/2026-11-15-whatsapp-orders-remaining-spec.md`, Part A (A1–A3). Background: `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` §2 and §8.

## Global Constraints

- **Implementers:** before reading raw source, run `graphify query "<question>"`, `graphify explain "<symbol>"` or `graphify path "<A>" "<B>"` from the repo root (see `AGENTS.md`). Load `superpowers:test-driven-development` before the first task and `superpowers:verification-before-completion` before claiming a task done.
- Work only in `backend/`. Never read or print `store/backend/.env` or any key or token.
- Never push, never stash, never switch to `main`. Branch: `feat/orders-push` from `main`.
- Check `free -h` before test runs. Run single files while working:
  `cd backend && unset PYTHONPATH VIRTUAL_ENV && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test uv run pytest -q tests/<file>`.
  The full suite runs in 4 chunks (last task only):
  `bash -c 'cd backend && unset PYTHONPATH && export DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test && ls tests/test_*.py > /tmp/t && split -n l/4 /tmp/t /tmp/chunk_ && for c in /tmp/chunk_a?; do uv run pytest -q $(cat $c) | tail -1; done'`.
  Never set `OTEL_SDK_DISABLED`. If Postgres is down: `docker start maneeo-backend-db`.
- `uv run ruff check src tests && uv run ruff format --check src tests && uv run mypy src` clean.
- Tests never call Firebase: the autouse fixture from Task 3 replaces the sender.
- Logs never contain an FCM token.
- Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- After the last task: `graphify update .` from the repo root.

## Review Focus

1. **An idempotent replay of `POST /api/v1/bot/orders`** (same key, same body): no second push (Task 3 test `test_replay_sends_no_push`).
2. **A 409 `order_total_changed`:** the order was not kept, so no push (Task 3 test `test_total_changed_sends_no_push`).
3. **The sender raises:** the order is still 201 and placed (Task 3 test `test_push_failure_never_fails_the_order`).
4. **A member registered with store A who switches to store B:** gets B's pushes only (Task 2 test `test_registering_again_moves_the_device_to_the_new_store`).
5. **A cashier and an inventory user:** cashier can read orders; inventory gets 403 (Task 1 test).

---

## File structure

| File | Responsibility |
|---|---|
| `store/backend/src/devices/__init__.py` | package |
| `store/backend/src/devices/models.py` | `DevicePushToken` |
| `store/backend/src/devices/schemas.py` | `PushTokenRequest` |
| `store/backend/src/devices/router.py` | `PUT /api/v1/devices/push-token`, `DELETE /api/v1/devices/push-token/{device_id}` |
| `store/backend/src/devices/push.py` | `PushMessage`, `PushSender`, `FirebasePushSender`, `get_push_sender`, `notify_new_order` |
| `store/backend/alembic/versions/<rev>_device_push_tokens.py` | migration, `down_revision = "b1c2d3e4f5a6"` |
| `store/backend/src/orders/router.py` | `orders.read` on list and detail |
| `store/backend/src/bot_api/router.py` | schedule the push after placing |
| `store/backend/src/main.py` | include the devices router |
| `store/backend/tests/test_orders_read_permission.py`, `test_device_push_tokens.py`, `test_new_order_push.py` | tests |

---

### Task 1: Order reads need `orders.read`

> The router already had the `orders.read` dependency, so this task became tests-only.

**Files:**
- Modify: `store/backend/src/orders/router.py` (`list_orders`, `get_order`)
- Test: `store/backend/tests/test_orders_read_permission.py`

**Interfaces:**
- Consumes: `require_permission` from `src/stores/dependencies.py`; test helpers `register_member` (`tests/orders_helpers.py`), `bootstrap_test_store` (`tests/conftest.py`), `place_test_order`.
- Both handlers add `_: Any = Depends(require_permission("orders.read"))`, as the action handlers do with `orders.manage`.

- [ ] **Step 1: Write the failing tests**

```python
async def test_inventory_role_cannot_list_or_read_orders() -> None:
    # owner bootstraps a store and places one order (place_test_order)
    # register_member(role="inventory") → GET /api/v1/orders → 403, error code "permission_denied"
    # GET /api/v1/orders/{id} → 403

async def test_cashier_can_list_and_read_orders() -> None:
    # register_member(role="cashier") → list 200 with 1 item, detail 200

async def test_owner_can_list_orders() -> None:
    # owner headers → 200
```

- [ ] **Step 2:** Run the file. Expected: the inventory test FAILS (200 instead of 403).
- [ ] **Step 3:** Add the permission dependency to both handlers.
- [ ] **Step 4:** Run the file and `tests/test_orders_*.py`. Expected: PASS.
- [ ] **Step 5:** Commit: `fix(orders): order reads need orders.read`.

---

### Task 2: Device push tokens

**Files:**
- Create: `store/backend/src/devices/__init__.py`, `models.py`, `schemas.py`, `router.py`, migration `store/backend/alembic/versions/<rev>_device_push_tokens.py`
- Modify: `store/backend/src/main.py` (include `devices_router` after `orders_router`), `store/backend/alembic/env.py` (add `import src.devices.models  # noqa: F401` beside the others)
- Test: `store/backend/tests/test_device_push_tokens.py`, and `store/backend/tests/test_migrations.py` if it lists tables

**Interfaces:**
- Produces:
  ```python
  class DevicePushToken(Base, UUIDPrimaryKeyMixin):
      __tablename__ = "device_push_tokens"
      store_id: Mapped[uuid.UUID]   # FK stores.id ON DELETE CASCADE, indexed
      user_id: Mapped[uuid.UUID]    # FK users.id ON DELETE CASCADE
      device_id: Mapped[uuid.UUID]
      fcm_token: Mapped[str]        # String(4096)
      updated_at: Mapped[datetime]  # timezone-aware, default utc_now, onupdate utc_now
      # UniqueConstraint("user_id", "device_id", name="uq_device_push_tokens_user_device")

  class PushTokenRequest(BaseModel):
      device_id: uuid.UUID
      fcm_token: str = Field(min_length=1, max_length=4096)

  devices_router = APIRouter(prefix="/api/v1/devices", tags=["devices"])
  ```
- `PUT /push-token` uses `get_current_tenant` (any active member). It upserts on (user_id, device_id) with `pg_insert(...).on_conflict_do_update`, setting store_id, fcm_token and updated_at, commits, returns 204.
- `DELETE /push-token/{device_id}` uses `get_current_user` (no store header needed). It deletes the caller's row, commits, returns 204, also when no row matched.
- Migration: upgrade creates the table, its unique constraint and an index on store_id; downgrade drops them.

- [ ] **Step 1: Write the failing tests**

```python
async def test_member_registers_a_token():
    # owner PUT {device_id, fcm_token: "tok-1"} → 204; one row with the owner's user_id and store_id

async def test_registering_again_replaces_the_token():
    # same device_id, fcm_token "tok-2" → still one row, token "tok-2"

async def test_registering_again_moves_the_device_to_the_new_store():
    # owner of two stores: PUT with X-Store-ID A, then B, same device_id → one row, store_id B

async def test_two_devices_are_two_rows():

async def test_delete_removes_only_the_callers_device():
    # owner and cashier each register device D1 (different users); owner DELETE D1 → cashier's row remains

async def test_delete_of_an_unknown_device_is_204():

async def test_token_length_is_checked():
    # fcm_token "" → 422; 4097 characters → 422

async def test_missing_auth_is_401():
```

- [ ] **Step 2:** Run the file. Expected: FAIL (404 on the route).
- [ ] **Step 3:** Implement the model, schema, router and migration; include the router in `main.py`.
- [ ] **Step 4:** Run the file and `tests/test_migrations.py`. Expected: PASS. Run `uv run alembic upgrade head` then `uv run alembic downgrade -1` and `upgrade head` against `retail_db_test`. Expected: no errors.
- [ ] **Step 5:** Commit: `feat(devices): register phones for push notifications`.

---

### Task 3: Push a new order to the store's order managers

**Files:**
- Create: `store/backend/src/devices/push.py`
- Modify: `store/backend/src/bot_api/router.py` (the place-order handler), `store/backend/tests/conftest.py` (autouse fake sender)
- Test: `store/backend/tests/test_new_order_push.py`

**Interfaces:**
- Consumes: `DevicePushToken` (Task 2); `ensure_firebase_app()` from `src/identity/firebase.py`; `ALL_PERMISSIONS` and `ROLE_PERMISSIONS`-backed membership loading as in `get_current_tenant`.
- Produces:
  ```python
  @dataclass(frozen=True)
  class PushMessage:
      token: str
      title: str
      body: str
      data: dict[str, str]

  class PushSender(Protocol):
      def send(self, messages: list[PushMessage]) -> list[str]:
          """Send; return the tokens FCM rejected as unregistered or invalid."""

  class FirebasePushSender:  # firebase_admin.messaging.send_each, AndroidConfig(priority="high")
      def send(self, messages: list[PushMessage]) -> list[str]: ...

  def get_push_sender() -> PushSender: ...   # module-level singleton, like get_user_admin

  async def notify_new_order(order_id: uuid.UUID, sender: PushSender) -> None: ...
  ```
- `notify_new_order` opens its own session with `async_session_factory()` from `src/shared/database.py`, loads the order and the tokens of active members with `orders.manage` (owner memberships always qualify; others through their roles' permissions), builds one `PushMessage` per token, calls `sender.send` via `asyncio.to_thread`, deletes rejected tokens, commits. Any exception is caught and logged as `push.new_order_failed order_id=<id> error=<type>`. It never raises.
- Message copy (exact):
  - title `f"Naya order #{number}"`
  - body `f"{money} · {'Delivery' if fulfilment == 'delivery' else 'Pickup'}"`, money `₹{rupees}` when paise is 0, else `₹{rupees}.{paise:02d}`.
  - data `{"type": "order_placed", "order_id": str(order.id), "number": str(order.number)}`.
- The place handler gains `background: BackgroundTasks` and `sender: PushSender = Depends(get_push_sender)`, and calls `background.add_task(notify_new_order, order.id, sender)` only on the path that created the order, after `await db.commit()`. The replay path and the 409 path add nothing.
- `tests/conftest.py`: an autouse fixture sets `app.dependency_overrides[get_push_sender]` to a `FakePushSender` that records messages and returns a configurable list of rejected tokens, as `fake_firebase_user_admin` does.

- [ ] **Step 1: Write the failing tests** (helpers from `tests/test_bot_place.py`: `api`, `store`, `sugar`, `place_body`; `create_bot_key`, `bot_headers` from `tests/bot_flow.py`)

```python
async def test_new_order_pushes_to_owner_and_cashier_not_inventory(fake_push_sender):
    # owner, cashier, inventory each PUT a token; bot places an order of ₹225
    # sender got 2 messages (owner and cashier tokens), none for inventory
    # title "Naya order #1", body "₹225 · Pickup"
    # data == {"type": "order_placed", "order_id": <id>, "number": "1"}

async def test_delivery_order_body_says_delivery(fake_push_sender):

async def test_paise_are_shown(fake_push_sender):
    # a total of 22550 paise → "₹225.50 · Pickup"

async def test_replay_sends_no_push(fake_push_sender):
    # same Idempotency-Key and body twice → 1 message in total

async def test_total_changed_sends_no_push(fake_push_sender):
    # expected_total_paise wrong → 409; 0 messages

async def test_push_failure_never_fails_the_order(fake_push_sender):
    # sender raises RuntimeError → POST is 201; GET /api/v1/orders lists the order

async def test_rejected_tokens_are_deleted(fake_push_sender):
    # sender reports the cashier's token rejected → that row is gone; owner's row stays

async def test_other_stores_tokens_get_nothing(fake_push_sender):
```

- [ ] **Step 2:** Run the file. Expected: FAIL (no `src.devices.push`).
- [ ] **Step 3:** Implement `push.py`, the conftest fixture and the place-handler change.
- [ ] **Step 4:** Run the file, `tests/test_bot_place.py` and `tests/test_bot_orders.py`. Expected: PASS.
- [ ] **Step 5:** Run ruff, format check, mypy, then the full suite in 4 chunks. Expected: clean and 0 failures.
- [ ] **Step 6:** Commit: `feat(orders): push new orders to the shop`. Then `graphify update .` from the repo root.
