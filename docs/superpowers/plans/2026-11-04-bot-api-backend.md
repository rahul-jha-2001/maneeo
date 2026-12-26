# Bot API (backend) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the backend a per-store bot key and a small `/api/v1/bot/*` allowlist (store,
catalogue, customer, place order, orders, outbox), so the bot service can work over HTTP
only.

**Architecture:**
- A new backend package `src/bot_api/` owns two tables (`bot_keys`, `bot_outbox`), the key
  service, the `X-Bot-Key` dependency and two routers: owner key management under
  `/api/v1/bot-keys` and bot endpoints under `/api/v1/bot`.
- The bot endpoints call existing services (`OrderService.place`, `open_orders_for`,
  `recent_completed_for`, `available_by_product`).
- Order status changes write `bot_outbox` rows through the existing
  `orders/notifications.py` seam.

**Tech Stack:** FastAPI, SQLAlchemy 2.1 async, Postgres, Alembic, pytest + httpx `ASGITransport`.

**Spec:** `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` §2
(bot_keys, bot_outbox), §6 (all of it), §9 "Status message". Design:
`docs/superpowers/specs/2026-11-03-whatsapp-orders-design.md` "Bot boundary".

## Global Constraints

- **Running tests:** `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test uv run pytest ...`.
  - Check free memory first (`free -h`).
  - The full suite is OOM-killed if run at once, so run it in 4 chunks:
    `ls tests/test_*.py > /tmp/t && split -n l/4 /tmp/t /tmp/chunk_`, then one pytest run
    per chunk.
  - Never set `OTEL_SDK_DISABLED`.
- **Lint and types:** `uv run ruff check src tests && uv run ruff format --check src tests && uv run mypy src` must stay clean.
- **SQLAlchemy 2.1 deprecations:** no `noload` and no `Result.tuples()`. Use `raiseload`, and use `dict(result.all())`.
- **Locks:**
  - A store row lock that only serialises work is `with_for_update(key_share=True)`.
  - Products are locked in ascending id order.
- **Errors:** errors are `AppException` subclasses in `src/shared/errors.py`, with the exact codes from spec §6.
- **The key:**
  - Format: `mbk_` + `secrets.token_urlsafe(32)`, 47 characters in total.
  - Only `hashlib.sha256(key).hexdigest()` and `key[:12]` are stored.
  - The plaintext is never logged, never stored, and never passed to idempotency records.
- **Commits:** every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Graph:** after the last task, run `graphify update .` from the repo root.

## Review Focus

1. **A key revoked while the bot is running:** the very next request gets 401 `invalid_bot_key` (Task 3 test `test_revoked_key_stops_on_next_request`).
2. **Products hidden from the bot:** a product that is inactive, or has no active option, never reaches the bot. When committed stock is above stock, available is 0, not negative (Task 4 tests).
3. **A replayed place request:**
   - With the same key and body: one order and the same response.
   - With the same key and a different body: 409 `idempotency_conflict`.
   - After a 409 `order_total_changed`: the same key with the right total succeeds, because the claim rolled back (Task 6 tests).
4. **Ack with another store's event ids:** they are ignored and stay undelivered for their own store (Task 7 test).
5. **One phone written two ways:** `9876543210` and `+919876543210` find the same customer and the same orders (Task 5 test).

---

## File structure

| File | Responsibility |
|---|---|
| `store/backend/alembic/versions/b1c2d3e4f5a6_bot_api.py` | Creates `bot_keys` and `bot_outbox` (down_revision `f7a8b9c0d1e2`) |
| `store/backend/src/bot_api/models.py` | `BotKey`, `BotOutboxEvent` |
| `store/backend/src/bot_api/keys.py` | Key generation, hashing, create/list/revoke, authenticate |
| `store/backend/src/bot_api/dependencies.py` | `BotCaller`, `get_bot_caller` (`X-Bot-Key`) |
| `store/backend/src/bot_api/schemas.py` | All request/response models for both routers |
| `store/backend/src/bot_api/catalogue.py` | `load_bot_catalogue` |
| `store/backend/src/bot_api/views.py` | `to_bot_order(order, bill_total_paise)` |
| `store/backend/src/bot_api/outbox.py` | `write_status_event`, `pending_events`, `ack_events` |
| `store/backend/src/bot_api/keys_router.py` | `/api/v1/bot-keys` (owner) |
| `store/backend/src/bot_api/router.py` | `/api/v1/bot/*` |
| `store/backend/src/orders/notifications.py` | Calls `write_status_event` |
| `store/backend/src/main.py` | Includes both routers |
| `store/backend/src/shared/errors.py` | New exceptions |
| `store/backend/tests/bot_flow.py` | Test helpers |
| `store/backend/tests/test_bot_*.py` | Tests per task |

---

### Task 1: Tables

**Files:**
- Create: `store/backend/alembic/versions/b1c2d3e4f5a6_bot_api.py`, `store/backend/src/bot_api/__init__.py`, `store/backend/src/bot_api/models.py`
- Test: `store/backend/tests/test_bot_schema.py`

**Interfaces:**
- Produces: `BotKey` with the columns of spec §2 `bot_keys`. `BotOutboxEvent` (table `bot_outbox`) with `id: int` (BigInteger `Identity()`), `payload: dict[str, Any]` (JSONB) and `delivered_at: datetime | None`.
- Constraint and index names:
  - `uq_bot_keys_key_hash`
  - `ix_bot_keys_store_id`
  - `ix_bot_outbox_pending` (on `(store_id, id)`, `postgresql_where=delivered_at IS NULL`)
- The models are imported where the other models are registered for Alembic, the same way `src/orders/models.py` is.

- [ ] **Step 1: Write the failing tests**

```python
async def test_bot_key_hash_is_unique(db_session, store_row) -> None:
    db_session.add(BotKey(store_id=store_row.id, key_prefix="mbk_aaaaaaaa", key_hash="a" * 64, label="one"))
    db_session.add(BotKey(store_id=store_row.id, key_prefix="mbk_bbbbbbbb", key_hash="a" * 64, label="two"))
    with pytest.raises(IntegrityError):
        await db_session.flush()

async def test_outbox_pending_index_is_partial(db_session) -> None:
    row = (await db_session.execute(text(
        "select indexdef from pg_indexes where indexname = 'ix_bot_outbox_pending'"))).scalar_one()
    assert "WHERE (delivered_at IS NULL)" in row
```

Use the fixtures that `tests/test_orders_schema.py` uses for a session and a store row.

- [ ] **Step 2:** Run `uv run pytest tests/test_bot_schema.py -v`. Expected: FAIL (import error).
- [ ] **Step 3:** Write the models and the migration. The migration's `downgrade` drops both tables.
- [ ] **Step 4:** Run `uv run alembic upgrade head` against `retail_db_test`, then the test. Expected: PASS. Then run `uv run alembic downgrade -1 && uv run alembic upgrade head`. Expected: no error.
- [ ] **Step 5:** Commit: `feat(bot-api): bot_keys and bot_outbox tables`.

---

### Task 2: Key management (owner)

**Files:**
- Create: `store/backend/src/bot_api/keys.py`, `store/backend/src/bot_api/schemas.py`, `store/backend/src/bot_api/keys_router.py`, `store/backend/tests/bot_flow.py`
- Modify: `store/backend/src/main.py`, `store/backend/src/shared/errors.py`
- Test: `store/backend/tests/test_bot_keys.py`

**Interfaces:**
- Produces, in `keys.py`:
  - `KEY_PREFIX = "mbk_"`
  - `generate_key() -> str`
  - `hash_key(key: str) -> str`
  - `create_key(db, *, store_id, user_id, label) -> tuple[BotKey, str]`: takes the store lock (`key_share=True`) and counts unrevoked keys. A third key raises `BotKeyLimitException` (409 `bot_key_limit`).
  - `list_keys(db, store_id) -> list[BotKey]`, newest first.
  - `revoke_key(db, *, store_id, key_id) -> None`: sets `revoked_at` once and is a no-op if already revoked. A key from another store raises `BotKeyNotFoundException` (404 `bot_key_not_found`).
- Produces, in `schemas.py`: `CreateBotKeyRequest {label: str (1..60, stripped)}`, `CreatedBotKey {id, key, key_prefix, label, created_at}`, `BotKeyInfo {id, key_prefix, label, created_at, last_used_at, revoked_at}`, `BotKeyList {keys: list[BotKeyInfo]}`.
- Produces, in `tests/bot_flow.py`:
  - `async def create_bot_key(client, headers, label="bot") -> str`, which returns the plaintext.
  - `def bot_headers(key: str) -> dict[str, str]`, which returns `{"X-Bot-Key": key}`.
- Routes: `POST/GET /api/v1/bot-keys` and `DELETE /api/v1/bot-keys/{key_id}`, all with `Depends(require_store_owner)`. POST commits and returns 201. DELETE returns 204.

- [ ] **Step 1: Write the failing tests** (helpers from `tests/orders_flow.py`: `api`, `store`)

```python
async def test_create_returns_key_once_and_list_hides_it() -> None:
    async with api() as c:
        _, h = await store(c)
        r = await c.post("/api/v1/bot-keys", json={"label": "Main bot"}, headers=h)
        assert r.status_code == 201
        key = r.json()["key"]
        assert key.startswith("mbk_") and len(key) == 47
        assert r.json()["key_prefix"] == key[:12]
        listed = (await c.get("/api/v1/bot-keys", headers=h)).json()["keys"]
        assert [k["label"] for k in listed] == ["Main bot"]
        assert "key" not in listed[0] and key not in str(listed)

async def test_third_live_key_is_refused_until_one_is_revoked() -> None:
    # create two → third is 409 bot_key_limit → DELETE one → third is 201

async def test_revoke_is_idempotent_and_store_scoped() -> None:
    # DELETE twice → 204, 204; revoked_at set once (unchanged on the second call)
    # a second store's owner deleting this id → 404 bot_key_not_found

async def test_only_the_owner_manages_keys() -> None:
    # a cashier member of the store → POST, GET and DELETE are 403

async def test_plaintext_key_is_not_stored() -> None:
    # after create: no bot_keys column and no idempotency_records row contains the plaintext
```

For the cashier, follow how `tests/test_orders_actions.py` adds a cashier member.

- [ ] **Step 2:** Run `uv run pytest tests/test_bot_keys.py -v`. Expected: FAIL (404 on the route).
- [ ] **Step 3:** Implement `keys.py`, the schemas, the router and the exceptions, and include the router in `main.py`.
- [ ] **Step 4:** Run the tests again. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot-api): owner-managed per-store bot keys`.

---

### Task 3: Bot authentication and `GET /bot/store`

**Files:**
- Create: `store/backend/src/bot_api/dependencies.py`, `store/backend/src/bot_api/router.py`
- Modify: `store/backend/src/bot_api/keys.py`, `store/backend/src/main.py`, `store/backend/src/shared/errors.py`
- Test: `store/backend/tests/test_bot_auth.py`

**Interfaces:**
- Produces:
  - `@dataclass(frozen=True) class BotCaller: store_id: uuid.UUID; key_id: uuid.UUID`
  - `async def get_bot_caller(x_bot_key: str | None = Header(None, alias="X-Bot-Key"), db=Depends(get_db)) -> BotCaller`
  - `keys.authenticate(db, key: str) -> BotKey`
  - `bot_router = APIRouter(prefix="/api/v1/bot", tags=["bot"])`. Every route on it takes `Depends(get_bot_caller)` and no other auth dependency.
- How `get_bot_caller` behaves:
  - A missing or blank header raises `BotKeyRequiredException` (401 `bot_key_required`).
  - A wrong prefix or length, or an unknown or revoked hash, raises `InvalidBotKeyException` (401 `invalid_bot_key`). The prefix and length check happens before any query.
  - On success it runs `UPDATE bot_keys SET last_used_at = now() WHERE id = :id AND (last_used_at IS NULL OR last_used_at < now() - interval '5 minutes')` and commits.
- `GET /api/v1/bot/store` → `BotStore {store_id, name}`.

- [ ] **Step 1: Write the failing tests**

```python
async def test_bot_key_reads_its_own_store_and_ignores_x_store_id() -> None:
    async with api() as c:
        sid, h = await store(c)
        other_sid, _ = await store(c, uid="other-owner", phone="+919800000098")
        key = await create_bot_key(c, h)
        r = await c.get("/api/v1/bot/store", headers={**bot_headers(key), "X-Store-ID": other_sid})
        assert r.status_code == 200 and r.json()["store_id"] == sid

async def test_missing_and_bad_keys() -> None:
    # no header → 401 bot_key_required; "mbk_short" → 401 invalid_bot_key;
    # a well-formed random mbk_ key → 401 invalid_bot_key

async def test_staff_token_cannot_use_bot_routes() -> None:
    # GET /api/v1/bot/store with the owner's staff headers (Authorization + X-Store-ID) → 401 bot_key_required

async def test_bot_key_cannot_use_staff_routes() -> None:
    # GET /api/v1/orders with only X-Bot-Key (+ X-Store-ID) → 401, and the code is the staff one, not a bot code

async def test_revoked_key_stops_on_next_request() -> None:
    # 200, then DELETE the key, then the same GET → 401 invalid_bot_key

async def test_last_used_at_is_throttled() -> None:
    # two GETs → last_used_at set once; move it 6 minutes back in the DB → the next GET updates it
```

- [ ] **Step 2:** Run the tests. Expected: FAIL.
- [ ] **Step 3:** Implement the dependency, `authenticate` and the route, and include `bot_router` in `main.py`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot-api): X-Bot-Key authentication and store endpoint`.

---

### Task 4: `GET /bot/catalogue`

**Files:**
- Create: `store/backend/src/bot_api/catalogue.py`
- Modify: `store/backend/src/bot_api/router.py`, `store/backend/src/bot_api/schemas.py`
- Test: `store/backend/tests/test_bot_catalogue.py`

**Interfaces:**
- Consumes: `available_by_product(db, store_id=..., product_ids=...)` from `src/orders/committed.py`, and `StoreSyncState.catalog_revision` / `stock_revision`.
- Produces:
  - `load_bot_catalogue(db, store_id) -> BotCatalogue`
  - `BotCatalogue {catalog_revision, stock_revision, products: list[BotProduct]}`
  - `BotProduct {id, name, base_unit, available_base_quantity, options: list[BotOption]}`
  - `BotOption {id, label, kind, price_paise, base_units_per_input_unit, priced_base_quantity}`
- Products are ordered by name and options by their existing display order (the order the catalogue sync snapshot uses).
- The route sets `ETag: "c{catalog_revision}-s{stock_revision}"`. When `If-None-Match` equals it, the route returns `Response(status_code=304)` after reading only the revisions.

- [ ] **Step 1: Write the failing tests** (`sugar`, `rice_pack`, `place`, `act`, `set_stock` from `tests/orders_flow.py`)

```python
async def test_catalogue_shows_available_after_accept() -> None:
    # sugar stock 100000; place 1500 and accept → that product's available_base_quantity == 98500

async def test_available_never_negative() -> None:
    # accept 1500, then set_stock to 1000 → available_base_quantity == 0

async def test_inactive_products_and_options_are_left_out() -> None:
    # deactivate the product → absent; a product whose only option is inactive → absent;
    # an inactive second option → that option absent, the product present

async def test_etag_gives_304_until_a_revision_moves() -> None:
    # GET → ETag; GET with If-None-Match → 304 with an empty body;
    # accept an order (stock revision bumps) → GET with the old ETag → 200 and a new ETag
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Use one query for products with their active options, and one `available_by_product` call for all the ids.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot-api): catalogue with available stock and ETag`.

---

### Task 5: Customer lookup and order reads

**Files:**
- Create: `store/backend/src/bot_api/views.py`
- Modify: `store/backend/src/bot_api/router.py`, `store/backend/src/bot_api/schemas.py`, `store/backend/src/orders/service.py` (only if `open_orders_for` / `recent_completed_for` don't already load `lines`: add `selectinload(models.Order.lines)`)
- Test: `store/backend/tests/test_bot_orders.py`

**Interfaces:**
- Produces:
  - `BotCustomer {phone, name: str | None, last_delivery_address: str | None}`
  - `BotOrderLine {product_id, selling_option_id, product_name, selling_option_label, base_quantity, packed_base_quantity, line_total_paise}`
  - `BotOrder` with the fields in spec §6
  - `BotOrderList {orders: list[BotOrder]}`
  - `to_bot_order(order: Order, bill_total_paise: int | None) -> BotOrder`, with lines in `position` order
- Routes:
  - `GET /bot/customers/{phone}`
  - `GET /bot/customers/{phone}/orders?state=open|past`. Any other state → 422 `invalid_status`.
  - `GET /bot/orders/{order_id}`. Another store's order → 404 `order_not_found`.
- The phone is normalised with `normalize_phone_number`. An invalid phone → 422.
- `name` is null when there is no customer, or when `display_name == phone_number`.
- `last_delivery_address` is the newest delivery order's address.

- [ ] **Step 1: Write the failing tests**

```python
async def test_unknown_customer_has_no_name_or_address() -> None:
    # GET /bot/customers/+919811111111 → {"phone": "+919811111111", "name": None, "last_delivery_address": None}

async def test_phone_placeholder_name_reads_as_null_and_address_is_latest_delivery() -> None:
    # place(customer_name="") for delivery at "Flat 1", then delivery at "Flat 2" → name None, address "Flat 2"

async def test_phone_written_two_ways_is_one_customer() -> None:
    # place with "+919876543210"; GET /bot/customers/9876543210/orders?state=open → that order

async def test_open_is_oldest_first_and_past_is_completed_newest_first() -> None:
    # three orders: one completed, two placed → open lists the two placed (oldest first), past lists one

async def test_order_from_another_store_is_404() -> None:
    # store B's key reading store A's order id → 404 order_not_found
```

Check whether `place_test_order` (`tests/orders_helpers.py`) takes `customer_phone`, `customer_name`, `fulfilment` and `delivery_address`. If it doesn't, add those keyword arguments there.

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Get `bill_total_paise` the way `OrderService.get` does, for orders that have a bill.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit: `feat(bot-api): customer lookup and order reads`.

---

### Task 6: `POST /bot/orders`

**Files:**
- Modify: `store/backend/src/bot_api/router.py`, `store/backend/src/bot_api/schemas.py`, `store/backend/src/shared/errors.py`
- Test: `store/backend/tests/test_bot_place.py`

**Interfaces:**
- Consumes: `OrderService.place(db, store_id=..., request=PlaceOrderRequest)`, `ScopedIdempotency.claim/complete`, `require_idempotency_key`, `request_hash` (as `src/orders/actions.py` uses them), `to_bot_order`.
- Produces:
  - `BotPlaceOrderRequest` = the `PlaceOrderRequest` fields, with `customer_name: str | None = None` and `expected_total_paise: NonNegativeInt` added. Before calling `place`, a null name becomes `""`, so the order gets the phone placeholder.
  - `OrderTotalChangedException` (409 `order_total_changed`, details `{total_paise, lines: [...]}` as spec §6).
- Route: `POST /bot/orders` → 201 `BotOrder`.
- Idempotency claim: `scope_type="bot_order"`, `scope_id=str(store_id)`, `store_id=store_id`, `user_id=None`, `route_template="/api/v1/bot/orders"`. A replay returns the stored 201 body.
- If `order.placed_total_paise != expected_total_paise`, raise `OrderTotalChangedException`. The request's transaction is then rolled back, including the claim.
- On success, commit.

- [ ] **Step 1: Write the failing tests**

```python
async def test_place_creates_a_placed_order_and_replay_returns_it() -> None:
    # sugar 1500 g at 15000/1000 g → expected_total_paise 22500 → 201, status "placed", number 1
    # same Idempotency-Key and body → 201, same id; GET /api/v1/orders (staff) lists exactly one

async def test_same_key_different_body_conflicts() -> None:
    # second call with base_quantity 2000 and the same key → 409 idempotency_conflict

async def test_changed_total_writes_nothing_and_the_key_is_reusable() -> None:
    # expected_total_paise 20000 → 409 order_total_changed, details.total_paise == 22500,
    #   details.lines[0].line_total_paise == 22500; staff order list is empty
    # same key with expected 22500 → 201

async def test_null_name_uses_the_phone_placeholder() -> None:
    # customer_name None → GET /bot/customers/{phone} name is None; later order with name "Ravi" → name "Ravi"

async def test_place_errors_pass_through() -> None:
    # delivery with no address → 400 delivery_address_required; empty lines → 400 empty_order

async def test_idempotency_key_required() -> None:
    # no Idempotency-Key header → the same status/code the staff order actions return without it
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run, then repeat `test_place_creates_a_placed_order_and_replay_returns_it` 5 times (`--count` isn't installed, so use a shell loop). Expected: PASS every time.
- [ ] **Step 5:** Commit: `feat(bot-api): place an order with the total the customer saw`.

---

### Task 7: Status outbox

**Files:**
- Create: `store/backend/src/bot_api/outbox.py`
- Modify: `store/backend/src/orders/notifications.py`, `store/backend/src/bot_api/router.py`, `store/backend/src/bot_api/schemas.py`
- Test: `store/backend/tests/test_bot_outbox.py`

**Interfaces:**
- Consumes: `to_bot_order`, the `Order` with `customer` and `lines` loaded. The seam is called after the order is flushed. If `lines` is not loaded at that point, load it with an explicit `selectinload` query. A lazy load is not allowed (async).
- Produces:
  - `write_status_event(db, *, order: Order, event: OrderEvent) -> None`. It does nothing when `event.to_status == "placed"`. Otherwise it adds a `BotOutboxEvent(kind="order_status", customer_phone=order.customer.phone_number, payload={"event": {"from_status", "to_status", "remark"}, "order": to_bot_order(...).model_dump(mode="json")})`. `bill_total_paise` comes from the order's bill when there is one.
  - `pending_events(db, store_id, limit) -> list[BotOutboxEvent]`, by id ascending, `delivered_at IS NULL`.
  - `ack_events(db, store_id, ids: list[int]) -> int`, an UPDATE scoped to the store and `delivered_at IS NULL`. It returns the row count.
- `notifications.order_status_changed` calls `write_status_event`.
- Routes:
  - `GET /bot/outbox?limit=` (1–100, default 50) → `BotOutbox {events: [{id, order_id, customer_phone, kind, payload, created_at}]}`
  - `POST /bot/outbox/ack {ids: list[int] (max 100)}` → `{acked: int}`, which commits

- [ ] **Step 1: Write the failing tests**

```python
async def test_placing_writes_no_event_but_accept_does() -> None:
    # place → outbox empty; accept → one event, payload.event.to_status == "accepted", order.number == 1

async def test_events_follow_the_lifecycle_in_order() -> None:
    # accept, pack, hand-over, pay → to_status list == ["accepted", "packed", "out_for_delivery", "completed"]
    #   (the hand-over status follows fulfilment); the packed event has order.bill_total_paise set

async def test_returned_event_carries_the_lines() -> None:
    # packed → return → last event payload.order.lines has product_id, selling_option_id, base_quantity

async def test_ack_hides_events_and_is_idempotent() -> None:
    # ack [id] → {"acked": 1}; GET → empty; ack [id] again → {"acked": 0}

async def test_ack_ignores_other_stores_ids() -> None:
    # store B acks store A's event id → {"acked": 0}; store A still sees it

async def test_failed_action_writes_no_event() -> None:
    # accept with a stale If-Match → 409; outbox empty
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement and update the seam's docstring.
- [ ] **Step 4:** Run these tests, then `tests/test_orders_*.py`. Expected: all PASS. The release-1 order tests must not change.
- [ ] **Step 5:** Commit: `feat(bot-api): order status outbox for the bot`.

---

### Task 8: Whole-suite verification

- [ ] **Step 1:** `free -h`. Then run the full backend suite in 4 chunks (Global Constraints). Expected: 0 failures in every chunk.
- [ ] **Step 2:** Run ruff check, ruff format check and mypy (Global Constraints). Expected: clean.
- [ ] **Step 3:** Run `cd .. && graphify update .`.
- [ ] **Step 4:** Commit any formatting fixes: `chore(bot-api): verification fixes`. Skip this if nothing changed.
