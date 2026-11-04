# Orders Backend Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make release 1 of the orders backend (already on `main`, `fe83fe3..f8ab716`) actually work and be tested: every order path runs end to end, version and idempotency guards hold, pack cannot deadlock with the counter, and the planned tests exist and pass.

**Architecture:** Write the missing test files from the original plan first, task by task, and fix the code each one exposes. The seven copy-pasted action bodies in `src/orders/service.py` are replaced by one shared action runner, so the version bump, idempotency completion, event, notification and response are written once. Pack takes its locks in one fixed order: order, store, products ascending.

**Tech Stack:** FastAPI, SQLAlchemy 2 async, Postgres, Alembic, pytest + httpx `ASGITransport`.

**Spec:** `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` and the original plan `docs/superpowers/plans/2026-11-03-orders-backend.md` (its Task 3–7 test lists are the acceptance tests here). Findings come from the whole-branch review of `fe83fe3..f8ab716`; each task names the finding numbers it closes (C = critical, I = important, M = minor).

## Global Constraints

- Work on a branch off `main`: `git checkout -b fix/orders-backend`. Do not commit to `main`.
- Everything in the original plan's Global Constraints still holds (statuses, permissions, committed/available, ascending product locks, route templates, remarks 1–500 after trimming, counter checkout unchanged).
- Test prefix `PT`: `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest`. Postgres: `cd backend && docker compose up -d --wait postgres` (the compose file is in `backend/`). Migrate the test DB if needed: same env, `.venv/bin/alembic upgrade head`.
- `cash_received_too_low` is HTTP **400** (the existing `CashReceivedTooLowException`), not 422.
- **Evidence rule:** every task's commit body ends with the exact last line of the `PT` run from its Step 4 (e.g. `412 passed, 2 skipped in 61.2s`). A task without that line is not done. Reviewers re-run the command and compare.
- Lint and types must be clean for touched code: `cd backend && .venv/bin/ruff check src/orders src/billing tests/test_orders_*.py tests/orders_helpers.py && .venv/bin/mypy src/orders src/billing`.
- Do not touch `.worktrees/`, `reports/`, `research_notes/`.

## Review Focus

1. A retry with the same Idempotency-Key after a timeout returns the first response (200, same body), never `503 idempotency_incomplete`. (Task 2)
2. An action sent with a stale `If-Match` (the screen showed an older version) is rejected with `409 version_conflict`, and the ETag grows by one after every action. (Task 2)
3. Pack and a counter checkout touching the same two products in opposite UUID order both finish; neither gets a deadlock error. (Task 4)
4. Paying an order that is not packed yet answers `409 order_invalid_transition`, not 404 or a payment error. (Task 5)
5. The bot looks up a customer's orders with the phone typed as `9811100001`: it finds the orders placed as `+919811100001`. (Task 1)

---

## File Structure

| File | Change |
|---|---|
| `tests/orders_helpers.py` | remove trailing `EOF`; type the helpers |
| `tests/test_orders_place.py` | replace placeholder with the original Task 3 tests |
| `tests/test_orders_actions.py` (new) | runner guarantees: ETag, stale version, replay, store isolation, permissions |
| `tests/test_orders_accept.py`, `test_orders_pack.py`, `test_orders_handover.py`, `test_orders_sync.py`, `test_orders_concurrency.py` (new) | original plan Tasks 4–7 tests plus the new cases below |
| `src/orders/actions.py` (new) | the shared action runner |
| `src/orders/service.py` | place/list/lookup fixes; each action becomes a small `apply` function on the runner; dead code removed |
| `src/orders/schemas.py` | `RemarkRequest` trims first; address length; list filters |
| `src/orders/committed.py` | materialise `product_ids` once; drop unused imports |
| `src/billing/stock_step.py` | empty bill raises |
| docs | correct the original plan and spec; tighten the agents playbook |

---

### Task 1: Place, list and customer lookups (closes C1 place half, C4, C7 partly, I11, M list/place items)

**Files:**
- Modify: `tests/orders_helpers.py` (delete the last line `EOF`), `src/orders/service.py` (`place` :31-145, `list` :165-229, `open_orders_for` :231, `recent_completed_for` :247), `src/orders/schemas.py`
- Test: `tests/test_orders_place.py`

**Interfaces:**
- Produces: `OrderService.list(db, tenant, statuses: list[str] | None, limit: int, cursor: str | None) -> OrderListResponse` raising `ValidationException(code="invalid_cursor")` for an undecodable cursor and `ValidationException(code="invalid_status")` for a status outside the nine; `open_orders_for` / `recent_completed_for` normalise `customer_phone` with `src.customers.service.normalize_phone_number` before comparing; `PlaceOrderRequest.delivery_address: str | None = Field(None, max_length=500)`; `place` stores `delivery_address=None` for pickup and raises `StoreNotFoundException` when the store is missing.

- [ ] **Step 1: Write the failing tests.** Replace `test_place_smoke` with every test listed in the original plan's Task 3 for `tests/test_orders_place.py` (same names and assertions), plus:

```python
async def test_lookups_normalise_the_phone() -> None:
    # placed with "+919811100001"
    assert [o.id for o in await OrderService.open_orders_for(s, store_id=sid, customer_phone="9811100001")] == [order_id]

async def test_list_rejects_a_bad_cursor_and_unknown_status() -> None:
    assert (await c.get("/api/v1/orders?cursor=xyz", headers=h)).json()["code"] == "invalid_cursor"
    assert (await c.get("/api/v1/orders?status=shipped", headers=h)).json()["code"] == "invalid_status"

async def test_pickup_order_drops_an_address_and_long_address_is_422() -> None: ...  # delivery_address is None; 501 chars → pydantic ValidationError
```

- [ ] **Step 2: Run** `PT tests/test_orders_place.py -q` — expect failures: `TypeError` from `price_for_base_quantity`, 500 on list, lookup miss.
- [ ] **Step 3: Fix.** `price_for_base_quantity(base_quantity=…, price_paise=…, priced_base_quantity=…)` (keyword-only); list builds `OrderLineCustomer(id=, phone_number=, display_name=)`; cursor and status validation as in Interfaces; lookups normalise; place address rules.
- [ ] **Step 4: Run** `PT tests/test_orders_place.py tests/test_orders_states.py tests/test_orders_schema.py -q` — all pass.
- [ ] **Step 5: Commit** `git commit -m "fix(orders): placing, listing and customer lookups work" -m "<last PT line>"`

---

### Task 2: One shared action runner (closes C5, C6)

**Files:**
- Create: `src/orders/actions.py`
- Modify: `src/orders/service.py` (`decline` :349, `cancel` :400 move onto the runner)
- Test: `tests/test_orders_actions.py`

**Interfaces:**
- Produces:
  ```python
  @dataclass
  class ActionResult:
      remark: str | None = None            # stored in orders.status_reason and the event
      shortages: list[Shortage] = field(default_factory=list)
      stock_changed: bool = False          # mark_sync_changed(db, store_id, "stock")

  Apply = Callable[[Order], Awaitable[ActionResult]]

  async def run_action(
      db: AsyncSession, tenant: TenantContext, *, order_id: uuid.UUID, action: str,
      expected_version: int, idempotency_key: uuid.UUID, body: dict[str, Any] | None,
      apply: Apply,
  ) -> OrderResponse
  ```
  `action` is one of `accept, decline, cancel, pack, hand_over, pay, return`; the route template uses `hand-over` for `hand_over`.
- Runner order, exactly: claim (`canonical_request_hash(path_params={"order_id": order_id}, body=body, preconditions={"if_match": expected_version})`) → if not owner, return the stored response → lock the order `FOR UPDATE` scoped to `tenant.store_id` (404 `order_not_found`) → version check (`VersionConflictException(details={"current_version": …})`) → `to = next_status(order.status, order.fulfilment, action)` → `result = await apply(order)` → set `status = to`, `status_reason` when `result.remark`, `version += 1`, `updated_at = utc_now()` → add the `OrderEvent` → flush → `await order_status_changed(...)` → mark stock if `result.stock_changed` → build the response (with shortages and bill total, see Task 5) → `await ScopedIdempotency.complete(...)` → `await flush_sync_changes(db)` → commit. No `db.refresh` of the order.

- [ ] **Step 1: Write the failing tests** (decline and cancel are the vehicles; they need no stock):

```python
async def test_etag_grows_by_one_after_each_action() -> None:
    assert r.headers["ETag"] == '"2"' and (await c.get(url, headers=h)).headers["ETag"] == '"2"'

async def test_stale_if_match_is_rejected() -> None:
    # decline with If-Match "1" succeeds (version becomes 2); cancel with If-Match "1" again:
    # the version check runs before the state check, so this is a version conflict
    assert r.status_code == 409 and r.json()["code"] == "version_conflict"

async def test_same_key_replays_the_first_response() -> None:
    first = await post(key); again = await post(key)
    assert again.status_code == 200 and again.json() == first.json()

async def test_same_key_with_a_different_body_is_a_conflict() -> None: ...  # 409 idempotency_conflict (existing code)

@pytest.mark.parametrize("name", ["accept", "decline", "cancel", "pack", "hand-over", "pay", "return"])
async def test_other_store_gets_404_for_every_action(name: str) -> None: ...

async def test_inventory_role_gets_403_for_manage_and_pack() -> None: ...
```

- [ ] **Step 2: Run** `PT tests/test_orders_actions.py -q` — expect ETag stays `"1"`, replay gives 503.
- [ ] **Step 3: Implement** `run_action` and rewrite `decline`/`cancel` as `apply` functions (decline/cancel return `ActionResult(remark=…, stock_changed=order.status == "accepted")` for cancel). The other five actions move onto the runner in Tasks 3–5.
- [ ] **Step 4: Run** `PT tests/test_orders_actions.py tests/test_orders_place.py -q` — pass (the 404 parametrised cases for not-yet-migrated actions already pass today).
- [ ] **Step 5: Commit** `git commit -m "fix(orders): one action runner; versions and idempotency now hold" -m "<last PT line>"`

---

### Task 3: Accept (closes C2)

**Files:**
- Modify: `src/orders/service.py` (`accept` :268-347 → `apply` on the runner)
- Test: `tests/test_orders_accept.py`

**Interfaces:**
- Consumes: `run_action`, `ActionResult`, `committed_by_product(…, exclude_order_id=)`.
- Produces: accept's `apply` locks the order's products ascending, fills `ActionResult(shortages=[Shortage(product_id, product_name, required, available)], stock_changed=True)`.

- [ ] **Step 1: Write the failing tests** — every test of the original plan's Task 4 (accept commits stock and bumps revision; short order accepted with shortage reported, exact dict `{"product_id", "product_name": "Sugar", "required": 1500, "available": 1000}`; decline needs a remark; cancel from accepted releases committed; accept twice → 409; stale version → 409; same key replays).
- [ ] **Step 2: Run** `PT tests/test_orders_accept.py -q` — expect 500 (`NameError: shortages`).
- [ ] **Step 3: Implement** accept on the runner.
- [ ] **Step 4: Run** `PT tests/test_orders_accept.py tests/test_orders_actions.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "fix(orders): accept reports shortages and commits stock" -m "<last PT line>"`

---

### Task 4: Pack, with one lock order (closes C1 pack half, C3, I8, I12, M packed-zero)

**Files:**
- Modify: `src/orders/service.py` (`pack` :452-635 → `apply`), `src/billing/stock_step.py:28-30`
- Test: `tests/test_orders_pack.py`, `tests/test_billing_steps.py`

**Interfaces:**
- Consumes: `run_action`; `next_bill_number(db, store_id)`; `deduct_stock_for_bill`.
- Produces: pack's `apply` in this order: (1) validate line ids and per-line quantities that need no stock (`invalid_pack_lines`, `confirmed_by_required`, `not_whole_packs`, `over_ordered`, `nothing_packed`); (2) `number = await next_bill_number(db, store_id)` (store row lock); (3) lock **every** product on the order once, ascending; (4) loose extras check against `stock − committed_by_product(...)` (`over_available`); (5) build `Bill(status="awaiting_payment", number=number, creator_user_id=tenant.user_id, version=1, total_paise=Σ, lines=[BillLine(...) for packed > 0])` — no `customer_id`, no `position`; `db.add(bill)`; flush; (6) `deduct_stock_for_bill`; (7) set every order line's `packed_base_quantity` (0 for unavailable) and `confirmed_by`, `order.bill_id`; return `ActionResult(stock_changed=True)`.
- `deduct_stock_for_bill` raises `EmptyBillException("Cannot deduct stock for an empty bill")` when `bill.lines` is empty.

- [ ] **Step 1: Write the failing tests** — every test of the original plan's Task 5 (exact values: 1500 g ordered, 1520 packed by scan → total 22800, stock 98480, one sale entry `("sale", -1520)`, committed `{}`; frozen price; unavailable line left off; nothing packed; fixed rules; loose extra 1700 rejected / 1600 accepted; confirmation needed; real stock short → 409 and nothing changes; line ids must match exactly; second pack with a new key → 409 and still one sale entry; product deactivated after placing still packs), plus:

```python
async def test_unavailable_line_stores_zero() -> None:
    assert line_b["packed_base_quantity"] == 0 and line_b["confirmed_by"] is None

async def test_pack_waits_for_a_counter_lock_and_finishes_without_deadlock() -> None:
    # products lo < hi; order packs lo exactly and hi with a loose extra.
    # A session holds FOR UPDATE on lo, the pack request starts, sleep 0.5 s,
    # the session then locks hi (must succeed: pack must not be holding hi), rolls back.
    assert pack_response.status_code == 200

# tests/test_billing_steps.py
async def test_deduct_stock_for_an_empty_bill_raises() -> None: ...  # EmptyBillException
```

- [ ] **Step 2: Run** `PT tests/test_orders_pack.py tests/test_billing_steps.py -q` — expect `TypeError` (`customer_id`), and the lock test to fail on the hi lock.
- [ ] **Step 3: Implement** pack on the runner in the order above; `mark_sync_changed` only through `ActionResult.stock_changed` and the stock step.
- [ ] **Step 4: Run** `PT tests/test_orders_pack.py tests/test_billing_steps.py tests/test_checkout.py tests/test_checkout_concurrency.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "fix(orders): pack builds a real bill and locks in one order" -m "<last PT line>"`

---

### Task 5: Hand over, pay, return, and bill totals (closes I9, I10)

**Files:**
- Modify: `src/orders/service.py` (`hand_over` :637, `pay` :685, `return_order` :761 → `apply`; `to_order_response` :858 and list summaries take the bill total)
- Test: `tests/test_orders_handover.py`

**Interfaces:**
- Produces: `to_order_response(order: Order, available: dict[uuid.UUID, int], bill_total_paise: int | None) -> OrderResponse`; `get`, `list` (one extra query `SELECT id, total_paise FROM bills WHERE id IN (...)`, no per-row query) and the runner fill `bill_total_paise` whenever `bill_id` is set. Pay's `apply` runs after the runner's `next_status` (so state is checked first), then loads the bill, `validate_settlement`, `record_settlement`.

- [ ] **Step 1: Write the failing tests** — every test of the original plan's Task 6, with `cash below total` expecting **400** `cash_received_too_low`, plus:

```python
async def test_pay_on_an_unpacked_order_is_an_invalid_transition() -> None:
    for status_setup in ("placed", "accepted"):
        assert r.status_code == 409 and r.json()["code"] == "order_invalid_transition"

async def test_bill_total_shows_on_detail_and_list_after_packing() -> None:
    assert detail["bill_total_paise"] == 22800
    assert next(i for i in listing["items"] if i["id"] == oid)["bill_total_paise"] == 22800
```

- [ ] **Step 2: Run** `PT tests/test_orders_handover.py -q` — expect 404 on pay-before-pack and `bill_total_paise` None.
- [ ] **Step 3: Implement** the three actions on the runner and the bill total plumbing. Delete `_available_for_order`.
- [ ] **Step 4: Run** `PT tests/test_orders_handover.py tests/test_orders_pack.py tests/test_orders_place.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "fix(orders): pay checks state first; bill total on every order view" -m "<last PT line>"`

---

### Task 6: Sync and concurrency tests (closes the rest of C7)

**Files:**
- Test: `tests/test_orders_sync.py`, `tests/test_orders_concurrency.py` (new; original plan Task 7)
- Modify: only if a test exposes a bug

**Interfaces:**
- Consumes: everything above.

- [ ] **Step 1: Write the tests** exactly as listed in the original plan's Task 7 (committed 0 when placed, 1500 after accept, 0 and stock 98500 after packing 1500; counter checkout and accept on two products in opposite order both 200; counter bill 800 g and pack 800 g against 1000 g → codes `[200, 409]`, final stock 200).
- [ ] **Step 2: Run** `PT tests/test_orders_sync.py tests/test_orders_concurrency.py -q`. If anything fails, fix the root cause in the owning code before continuing.
- [ ] **Step 3: Run the whole suite** `PT -q -k "not real_model"` — all pass.
- [ ] **Step 4: Commit** `git commit -m "test(orders): committed stock in sync and counter concurrency" -m "<last PT line>"`

---

### Task 7: Clean-up and document corrections (closes M items; fixes the plan and process)

**Files:**
- Modify: `src/orders/service.py`, `src/orders/committed.py`, `src/orders/schemas.py`, `tests/orders_helpers.py`, `docs/superpowers/plans/2026-11-03-orders-backend.md`, `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md`, `.cursor/agents/orders-playbook.md`
- Test: `tests/test_orders_actions.py`

**Interfaces:** none new.

- [ ] **Step 1: Write the failing test**

```python
def test_remark_is_trimmed_before_the_length_check() -> None:
    assert RemarkRequest(remark="  " + "a" * 500 + "  ").remark == "a" * 500
```

- [ ] **Step 2: Run** `PT tests/test_orders_actions.py -q -k remark` — fails (`max_length` runs before trimming).
- [ ] **Step 3: Clean up:**
  - `RemarkRequest`: drop `max_length` from `Field`, keep the trimming validator.
  - Remove the dead code and imports the review lists: `db.rollback() if False`, the unreachable `break`, the no-op `try/except: raise`, `base64`/`json` in `committed.py`.
  - Move function-local imports to module top. Annotate every signature in `src/orders/` and `tests/orders_helpers.py`.
  - `committed_by_product` / `available_by_product`: `ids = list(product_ids)` once.
- [ ] **Step 4: Correct the documents:**
  - Original plan: the compose path is `backend/`. Task 5's lock order becomes "order → store (bill number) → all products ascending". Remove the garbled sentence in Task 1 Step 3. `cash_received_too_low` is 400.
  - Spec §4: `cash_received_too_low` is 400.
  - Playbook, "Commit discipline": add "the commit body ends with the last line of the task's `PT` run". Workflow step 3 for reviewers: "paste the `PT` summary line you got".
- [ ] **Step 5: Verify** `PT -q -k "not real_model"` passes, and the lint/type command in Global Constraints is clean.
- [ ] **Step 6: Commit** `git commit -m "chore(orders): clean-up and plan corrections" -m "<last PT line>"`, then run `graphify update .` from the repo root.

---

## After the tasks

A fresh whole-branch review of `fix/orders-backend` against this plan and the original plan's Review Focus. It re-runs every test file named here. Merge to `main` only after it passes and you approve.
