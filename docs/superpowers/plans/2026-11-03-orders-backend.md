# Orders Backend (Release 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A backend order service: orders that are placed (by the bot, through a service call), accepted, packed into a real bill with exactly-once stock deduction, handed over, paid (cash or UPI) or returned, with committed stock exposed to the app.

**Architecture:** New `src/orders/` module (models, state rules, committed-stock query, service, router) beside billing. Billing checkout is split internally into a stock step and a payment step so orders reuse the exact counter-sale path. Every order action is one transaction guarded by `If-Match` version and `Idempotency-Key`, locking products in ascending UUID order like checkout.

**Tech Stack:** FastAPI, SQLAlchemy 2 async, Postgres, Alembic, pytest + httpx `ASGITransport`.

**Spec:** `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` (sections 1–5, 8, 9), with `…-design.md` and `…-prd.md` beside it.

## Global Constraints

- All work under `backend/`. Test command prefix (call it `PT`): `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest`. If Postgres is down: `cd backend && docker compose up -d --wait postgres` (the compose file is in `backend/`).
- Order statuses, exactly: `placed, accepted, declined, cancelled, packed, out_for_delivery, ready_for_pickup, completed, returned`. Fulfilment: `pickup, delivery`. Payment method: `cod`. `confirmed_by`: `scan, photo, manual`.
- Bill statuses: `draft, awaiting_payment, completed, cancelled`.
- Permissions: `orders.read`, `orders.manage`, `orders.pack`; cashier gets all three; owner gets all via `ALL_PERMISSIONS`.
- Committed = Σ `order_lines.base_quantity` of orders in `accepted`; available = `stock_base_quantity` − committed; never stored.
- Counter checkout behaviour, API and existing tests (`tests/test_checkout.py`, `tests/test_checkout_concurrency.py`, `tests/test_billing*.py`) do not change.
- Product rows are always locked `FOR UPDATE` in ascending UUID order.
- Route templates for idempotency: `/api/v1/orders/{order_id}/<action>` with action in `accept, decline, cancel, pack, hand-over, pay, return`.
- Remarks are 1–500 characters after trimming. Money in integer paise; prices via `src.shared.money.price_for_base_quantity`.
- After any schema change: `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/alembic upgrade head`.
- After code changes: `graphify update .` from the repo root (AGENTS.md).

## Review Focus

1. The current app lists bills and only knows `draft | completed | cancelled`: an `awaiting_payment` bill must not appear in `GET /api/v1/bills` unless that status is asked for explicitly. (Task 2)
2. Packed tapped twice or retried with a new Idempotency-Key: stock is deducted exactly once; the second call gets `409 order_invalid_transition`. (Task 5)
3. A counter checkout and an order accept/pack on the same products at the same time: both finish, no deadlock, stock never negative. (Task 7)
4. A pack body whose line ids are missing, repeated, or from another order: rejected with `422 invalid_pack_lines`, nothing changes. (Task 5)
5. Another store's order id used with this store's headers: `404 order_not_found` for read and every action. (Task 3, Task 4)

---

## File Structure

| File | Responsibility |
|---|---|
| `src/billing/stock_step.py` (new) | `deduct_stock_for_bill`: lock, check, cost snapshot, deduct, ledger `sale`, mark stock |
| `src/billing/payment_step.py` (new) | `record_settlement`: method validation, settlement row, bill completed |
| `src/billing/numbers.py` (new) | `next_bill_number`: store lock + max+1 (moved from `draft_commands.py`) |
| `src/billing/checkout_service.py` | calls the two steps |
| `src/orders/models.py` (new) | `Order`, `OrderLine`, `OrderEvent` |
| `src/orders/states.py` (new) | pure transition table `next_status` |
| `src/orders/committed.py` (new) | `committed_by_product`, `available_by_product` |
| `src/orders/notifications.py` (new) | `order_status_changed` seam (no-op now) |
| `src/orders/schemas.py` (new) | request/response models |
| `src/orders/service.py` (new) | `OrderService`: place, list, get, transitions |
| `src/orders/router.py` (new) | `/api/v1/orders` endpoints |
| `alembic/versions/<new>_orders.py` (new) | tables, bill status, permissions |
| `src/shared/errors.py`, `src/stores/dependencies.py`, `src/main.py`, `alembic/env.py`, `src/billing/service.py`, `src/sync/schemas.py`, `src/sync/service.py` | small changes noted per task |
| `tests/orders_helpers.py` (new) | `place_test_order`, `register_member`, `action` |

---

### Task 1: Split checkout into a stock step and a payment step

**Files:**
- Create: `src/billing/stock_step.py`, `src/billing/payment_step.py`, `src/billing/numbers.py`
- Modify: `src/billing/checkout_service.py` (steps 2, 4–9), `src/billing/draft_commands.py:146-154`
- Test: `tests/test_billing_steps.py`

**Interfaces:**
- Produces:
  - `async def deduct_stock_for_bill(db: AsyncSession, *, store_id: uuid.UUID, actor_user_id: uuid.UUID, bill: Bill) -> None` — sums `bill.lines` per product, locks products ascending, raises `InsufficientStockException(details={"product_id","available","required"})`, snapshots cost onto lines, deducts, adds `InventoryLedgerEntry(type="sale", delta=-qty, reason=f"Sale on bill #{bill.number}", bill_id=bill.id)`, bumps `product.version`, `mark_sync_changed(db, store_id, "stock")`. Raises `NotFoundException` if a product is missing.
  - `async def validate_settlement(db: AsyncSession, *, store_id: uuid.UUID, request: CheckoutRequest, total_paise: int, customer: Customer | None) -> None` — today's method checks, raised before any stock change: cash below total (`CashReceivedTooLowException`), UPI profile missing (`UpiNotConfiguredException`), credit without customer or with a past due date.
  - `async def record_settlement(db: AsyncSession, *, store_id: uuid.UUID, actor_user_id: uuid.UUID, bill: Bill, request: CheckoutRequest, customer: Customer | None) -> BillSettlement` — the per-method settlement values (cash change, UPI reference, credit outstanding), settlement row, `bill.total_paise`, `status="completed"`, `completed_at`, `version += 1`, `updated_at`; wires `settlement.customer` and `bill.settlement` in memory.
  - `async def next_bill_number(db: AsyncSession, store_id: uuid.UUID) -> int` — `SELECT stores … FOR UPDATE`, then max+1.

- [ ] **Step 1: Write the failing tests** in `tests/test_billing_steps.py`. Build a bill through the API (owner via `bootstrap_test_store`, product via `tests.draft_sync_helpers.create_product(kind="measured", opening_stock=5000)`, `POST /api/v1/bills`, add a 2000 g line), then open `async_session_factory()`, load the bill with `selectinload(Bill.lines)` and call the step:

```python
async def test_deduct_stock_for_bill_deducts_and_writes_one_sale_entry_per_product() -> None:
    ...  # after deduct_stock_for_bill(...) and commit
    assert product.stock_base_quantity == 3000
    assert [(e.type, e.delta_base_quantity, e.bill_id) for e in entries] == [("sale", -2000, bill.id)]
    assert bill.lines[0].line_cost_total_paise is not None

async def test_deduct_stock_for_bill_refuses_short_stock_and_changes_nothing() -> None:
    ...  # line of 6000 g against 5000 g stock
    with pytest.raises(InsufficientStockException) as err:
        await deduct_stock_for_bill(...)
    assert err.value.details == {"product_id": str(pid), "available": 5000, "required": 6000}

async def test_next_bill_number_continues_the_store_sequence() -> None:
    assert await next_bill_number(session, store_id) == existing_max + 1
```

- [ ] **Step 2: Run** `PT tests/test_billing_steps.py -q` — expect ImportError (modules missing).
- [ ] **Step 3: Implement** the three functions by moving the existing code out of `checkout_service.py` (steps 4–9) and `draft_commands.py` (number allocation); `CheckoutService.checkout` keeps idempotency, bill lock, status/version/creator/draft guards, customer upsert, then calls `validate_settlement`, `deduct_stock_for_bill`, `record_settlement` in that order (today's order: method checks before any stock change), then response/idempotency/flush/commit exactly as before.
- [ ] **Step 4: Run** `PT tests/test_billing_steps.py tests/test_checkout.py tests/test_checkout_concurrency.py tests/test_billing.py tests/test_billing_workspace.py -q` — all pass.
- [ ] **Step 5: Commit** `git add store/backend/src/billing store/backend/tests/test_billing_steps.py && git commit -m "refactor(billing): split checkout into stock and payment steps"`

---

### Task 2: Order tables, bill status, permissions

**Files:**
- Create: `src/orders/__init__.py`, `src/orders/models.py`, `alembic/versions/<rev>_orders.py` (down_revision = current head `c3d4e5f60718`)
- Modify: `src/billing/models.py` (`chk_bills_status`), `src/stores/dependencies.py` (`ALL_PERMISSIONS`, `ROLE_PERMISSIONS["cashier"]`), `alembic/env.py` (import `src.orders.models`), `src/billing/service.py:261-262` (`list_bills`)
- Test: `tests/test_migrations.py`, `tests/test_orders_schema.py`

**Interfaces:**
- Produces: SQLAlchemy models with the columns of technical spec §2 (`Order.lines` relationship ordered by `position`, `Order.events` ordered by `created_at`, `Order.customer` relationship, `OrderLine.order`), check constraint names `chk_orders_status`, `chk_orders_fulfilment`, `chk_orders_delivery_address`, `chk_orders_payment_method`, `chk_order_lines_kind`, `chk_order_lines_base_unit`, `chk_order_lines_confirmed_by`, `chk_order_lines_packed_non_negative`.
- `list_bills(status=None)` excludes `awaiting_payment`; `status="awaiting_payment"` returns only those.

- [ ] **Step 1: Write the failing tests.**

```python
# tests/test_migrations.py
def test_orders_migration_creates_tables_and_grants_cashier(migration_db: MigrationDatabase) -> None:
    migration_db.run_alembic("upgrade", "head")
    assert migration_db.scalar("SELECT to_regclass('public.orders') IS NOT NULL") is True
    assert migration_db.scalar("SELECT count(*) FROM role_permissions rp JOIN roles r ON r.id = rp.role_id WHERE r.code = 'cashier' AND rp.permission_code LIKE 'orders.%'") == 3

def test_orders_migration_downgrade_succeeds_when_empty(migration_db: MigrationDatabase) -> None:
    migration_db.run_alembic("upgrade", "head")
    migration_db.run_alembic("downgrade", "-1")
    assert migration_db.scalar("SELECT to_regclass('public.orders')") is None

# tests/test_orders_schema.py
async def test_delivery_order_without_address_is_rejected_by_the_database() -> None: ...  # IntegrityError
async def test_bill_list_hides_awaiting_payment_unless_asked() -> None:
    # insert an awaiting_payment bill directly via session; GET /api/v1/bills
    assert all(b["status"] != "awaiting_payment" for b in default_items)
    assert [b["id"] for b in asked_items] == [str(bill_id)]
```

- [ ] **Step 2: Run** `PT tests/test_migrations.py -k orders tests/test_orders_schema.py -q` — expect failures (no table / bill visible).
- [ ] **Step 3: Implement** models and migration (tables, indexes and checks of spec §2; replace `chk_bills_status`; insert the three permission rows with descriptions and the cashier `role_permissions`; downgrade refuses with a clear error if `orders` has rows, like `test_billing_migration_downgrade_refuses_when_data_exists`). In `list_bills`, when `status` is falsy add `Bill.status != "awaiting_payment"`.
- [ ] **Step 4: Migrate the test DB** (Global Constraints command), then run `PT tests/test_migrations.py tests/test_orders_schema.py tests/test_billing.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "feat(orders): order tables, awaiting_payment bills, order permissions"` (add the files above).

---

### Task 3: Place, committed stock, read API

**Files:**
- Create: `src/orders/states.py`, `src/orders/committed.py`, `src/orders/notifications.py`, `src/orders/schemas.py`, `src/orders/service.py`, `src/orders/router.py`, `tests/orders_helpers.py`
- Modify: `src/shared/errors.py`, `src/main.py` (include `orders_router`)
- Test: `tests/test_orders_states.py`, `tests/test_orders_place.py`

**Interfaces:**
- Consumes: Task 2 models; `CustomerService.upsert_for_checkout`.
- Produces:
  - `states.next_status(status: str, fulfilment: str, action: str) -> str` per spec §1 table; raises `OrderInvalidTransitionException(details={"status","action"})`. Actions: `accept, decline, cancel, pack, hand_over, pay, return`.
  - `committed.committed_by_product(db, *, store_id, product_ids: Iterable[UUID] | None = None, exclude_order_id: UUID | None = None) -> dict[UUID, int]` and `available_by_product(db, *, store_id, product_ids) -> dict[UUID, int]`.
  - `notifications.order_status_changed(db, *, order: Order, event: OrderEvent) -> None` (no-op; docstring says release 2 writes the outbox here).
  - `schemas.PlaceOrderLine(product_id, selling_option_id, base_quantity: PositiveInt)`, `PlaceOrderRequest(customer_phone, customer_name, fulfilment: Literal["pickup","delivery"], delivery_address: str | None, conversation_id: UUID | None, lines: list[PlaceOrderLine])`, `OrderResponse`, `OrderSummary`, `OrderListResponse`, `Shortage` (fields of spec §4).
  - `OrderService.place(db, *, store_id, request) -> Order` (flushes, does not commit), `OrderService.get(db, tenant, order_id) -> OrderResponse`, `OrderService.list(db, tenant, statuses, limit, cursor) -> OrderListResponse`, `OrderService.open_orders_for(db, *, store_id, customer_phone) -> list[Order]`, `OrderService.recent_completed_for(db, *, store_id, customer_phone, limit=5) -> list[Order]`, `to_order_response(order, available: dict[UUID, int]) -> OrderResponse`.
  - Errors (in `src/shared/errors.py`): `OrderNotFoundException` (404 `order_not_found`), `OrderInvalidTransitionException` (409 `order_invalid_transition`), `EmptyOrderException` (422 `empty_order`), `DeliveryAddressRequiredException` (422 `delivery_address_required`), `InvalidPackLinesException` (422 `invalid_pack_lines`), `InvalidPackedQuantityException` (422 `invalid_packed_quantity`, details `{"order_line_id","reason"}`), `NothingPackedException` (409 `nothing_packed`).
  - Test helpers: `place_test_order(store_id: str, lines: list[tuple[UUID, UUID, int]], *, fulfilment="pickup", address=None, phone="+919811100001", name="Asha") -> UUID` (opens a session, calls `place`, commits); `register_member(client, *, owner_headers, uid, phone, role: str) -> dict[str, str]` (generalises `tests/test_sync_api.register_cashier`); `action(client, headers, order_id, name, body=None, version=None) -> Response` (GETs the ETag when `version` is None, sends If-Match and a fresh Idempotency-Key).

- [ ] **Step 1: Write the failing tests.**

```python
# tests/test_orders_states.py
@pytest.mark.parametrize(("status","fulfilment","action","to"), [
    ("placed","pickup","accept","accepted"), ("placed","pickup","decline","declined"),
    ("accepted","pickup","cancel","cancelled"), ("accepted","pickup","pack","packed"),
    ("packed","delivery","hand_over","out_for_delivery"), ("packed","pickup","hand_over","ready_for_pickup"),
    ("ready_for_pickup","pickup","pay","completed"), ("out_for_delivery","delivery","return","returned"),
])
def test_allowed_transitions(status, fulfilment, action, to): assert next_status(status, fulfilment, action) == to

@pytest.mark.parametrize(("status","action"), [("placed","pack"), ("accepted","decline"), ("packed","cancel"), ("packed","pay"), ("completed","return"), ("declined","accept")])
def test_other_transitions_are_rejected(status, action): ...  # OrderInvalidTransitionException, details == {"status": status, "action": action}

# tests/test_orders_place.py
async def test_place_creates_order_lines_event_and_customer() -> None:
    # measured product 15000 paise per 1000 g; place 1500 g
    assert body["status"] == "placed" and body["number"] == 1
    assert body["placed_total_paise"] == 22500
    assert body["lines"][0]["unit_price_paise"] == 15000
    assert body["customer"]["phone_number"] == "+919811100001"
    assert [e["to_status"] for e in body["events"]] == ["placed"]

async def test_order_numbers_are_per_store() -> None: ...  # two stores → both start at 1
async def test_place_rejects_empty_inactive_and_partial_packs() -> None: ...  # EmptyOrderException, ProductInactiveException, InvalidFixedQuantityException (1500 g of a 1000 g pack)
async def test_delivery_needs_an_address() -> None: ...  # DeliveryAddressRequiredException
async def test_committed_counts_only_accepted_orders() -> None:
    # place two orders, set one to accepted directly in the session
    assert await committed_by_product(s, store_id=sid) == {pid: 1500}
    assert (await available_by_product(s, store_id=sid, product_ids=[pid]))[pid] == 100000 - 1500

async def test_list_is_oldest_first_and_filters_by_status() -> None: ...
async def test_customer_lookups_for_the_bot() -> None: ...  # open_orders_for → placed/accepted/packed/out_for_delivery/ready_for_pickup only; recent_completed_for → completed, newest first, at most limit
async def test_other_store_cannot_read_the_order() -> None: ...  # 404 order_not_found
async def test_inventory_role_cannot_read_orders_and_cashier_can() -> None: ...  # 403 / 200
```

- [ ] **Step 2: Run** `PT tests/test_orders_states.py tests/test_orders_place.py -q` — expect ImportError.
- [ ] **Step 3: Implement.** `place`: validate lines non-empty and address; lock the store row and take `max(Order.number)+1`; load products/options with `store_id` scope; reject inactive; fixed requires `base_quantity % base_units_per_input_unit == 0`; snapshot fields and current `price_paise`/`priced_base_quantity`; `line_total_paise = price_for_base_quantity(...)`; customer via `upsert_for_checkout` (`display_name = customer_name.strip() or phone`); event `action="place"`, `from_status=None`; call `order_status_changed`. Router: `GET ""` (`orders.read`, repeatable `status` query, `limit` clamp 1–100, cursor on `(created_at, id)` ascending) and `GET /{order_id}` with `ETag`; register in `src/main.py`.
- [ ] **Step 4: Run** `PT tests/test_orders_states.py tests/test_orders_place.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "feat(orders): place orders, committed stock, read API"`

---

### Task 4: Accept, decline, cancel

**Files:**
- Modify: `src/orders/service.py`, `src/orders/router.py`, `src/orders/schemas.py`
- Test: `tests/test_orders_accept.py`

**Interfaces:**
- Consumes: Task 3 (`next_status`, `committed_by_product`, `to_order_response`, helpers).
- Produces: `OrderService.accept(db, tenant, order_id, expected_version, idempotency_key) -> OrderResponse` (with `shortages`), `OrderService.decline(..., remark: str)`, `OrderService.cancel(..., remark: str)`; `RemarkRequest(remark: str)` (trimmed, 1–500). Shared private flow all later transitions reuse: idempotency claim (`scope_type="store_user"`, route template per Global Constraints, `canonical_request_hash(path_params={"order_id"}, body, preconditions={"if_match"})`) → lock order `FOR UPDATE` scoped to store (404 otherwise) → version check (`VersionConflictException(details={"current_version"})`) → `next_status` → mutate → event (`actor_user_id=tenant.user_id`) → `order.version += 1` → `order_status_changed` → idempotency complete → `flush_sync_changes` → commit.

- [ ] **Step 1: Write the failing tests.**

```python
async def test_accept_commits_stock_and_bumps_stock_revision() -> None:
    assert body["status"] == "accepted" and body["shortages"] == []
    assert manifest_after["stock_revision"] == manifest_before["stock_revision"] + 1
    assert stock_item["stock_base_quantity"] == 100000  # nothing deducted yet

async def test_accept_short_order_is_allowed_and_reports_the_shortage() -> None:
    # stock 1000 g, order 1500 g
    assert body["status"] == "accepted"
    assert body["shortages"] == [{"product_id": str(pid), "product_name": "Sugar", "required": 1500, "available": 1000}]

async def test_decline_needs_a_remark_and_keeps_it() -> None: ...  # 422 without; status_reason == "Stock khatam"
async def test_cancel_from_accepted_releases_committed() -> None: ...  # committed_by_product == {}
async def test_accept_twice_is_an_invalid_transition() -> None: ...  # 409 order_invalid_transition
async def test_stale_version_is_rejected() -> None: ...  # 409 version_conflict
async def test_same_idempotency_key_replays_the_first_response() -> None: ...
async def test_other_store_cannot_act_on_the_order() -> None: ...  # 404
async def test_inventory_role_cannot_accept() -> None: ...  # 403
```

- [ ] **Step 2: Run** `PT tests/test_orders_accept.py -q` — expect 404/405 (routes missing).
- [ ] **Step 3: Implement.** Accept locks the order's products ascending before computing shortages (`required` per product vs `stock − committed_by_product(exclude_order_id=order.id)`), then `mark_sync_changed(db, store_id, "stock")`. Cancel bumps stock only when cancelling from `accepted`. Routes `POST /{order_id}/accept|decline|cancel` with `orders.manage`, `require_if_match`, `require_idempotency_key`, `ETag`.
- [ ] **Step 4: Run** `PT tests/test_orders_accept.py tests/test_orders_place.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "feat(orders): accept, decline and cancel"`

---

### Task 5: Pack into a bill

**Files:**
- Modify: `src/orders/service.py`, `src/orders/router.py`, `src/orders/schemas.py`
- Test: `tests/test_orders_pack.py`

**Interfaces:**
- Consumes: Task 1 `deduct_stock_for_bill`, `next_bill_number`; Task 3–4 flow.
- Produces: `PackLine(order_line_id: UUID, packed_base_quantity: NonNegativeInt, confirmed_by: Literal["scan","photo","manual"] | None)`, `PackRequest(lines: list[PackLine])`; `OrderService.pack(db, tenant, order_id, expected_version, idempotency_key, request) -> OrderResponse` (response has `bill_id`, `bill_total_paise`).

- [ ] **Step 1: Write the failing tests.**

```python
async def test_pack_creates_awaiting_payment_bill_from_packed_amounts_and_deducts_once() -> None:
    # accepted order: 1500 g sugar (measured, 15000/1000 g); packed 1520 g by scan
    assert body["status"] == "packed" and body["bill_total_paise"] == 22800
    assert bill["status"] == "awaiting_payment" and bill["lines"][0]["base_quantity"] == 1520
    assert stock_after == 100000 - 1520
    assert sale_entries == [("sale", -1520)]
    assert await committed_by_product(s, store_id=sid) == {}

async def test_pack_uses_the_order_price_not_the_current_price() -> None: ...  # change option price before packing; bill line keeps 15000
async def test_unavailable_lines_are_left_off_the_bill() -> None: ...  # packed 0 → bill has 1 line
async def test_nothing_packed_is_refused() -> None: ...  # 409 nothing_packed, no bill
async def test_fixed_pack_over_ordered_or_partial_is_rejected() -> None: ...  # 422 invalid_packed_quantity, reasons "over_ordered" / "not_whole_packs"
async def test_loose_extra_must_come_from_available_stock() -> None:
    # stock 2000 g; this order 1500 g accepted; another accepted order 400 g → available 100
    assert (await pack(1700)).json()["code"] == "invalid_packed_quantity"   # extra 200 > 100
    assert (await pack(1600)).status_code == 200                           # extra 100 ≤ 100

async def test_packed_line_needs_a_confirmation_method() -> None: ...  # 422 when packed > 0 and confirmed_by is None
async def test_real_stock_short_is_reported_and_nothing_changes() -> None: ...  # 409 insufficient_stock; order still accepted; no bill
async def test_pack_lines_must_match_the_order_exactly() -> None: ...  # missing, repeated, foreign line id → 422 invalid_pack_lines
async def test_second_pack_with_new_key_does_not_deduct_again() -> None: ...  # 409 order_invalid_transition; one sale entry
async def test_pack_works_for_a_product_deactivated_after_placing() -> None: ...  # 200
```

- [ ] **Step 2: Run** `PT tests/test_orders_pack.py -q` — expect 404/405.
- [ ] **Step 3: Implement.** After the transition guard: validate line ids (set equality, no repeats); per line: `packed > 0` needs `confirmed_by`; fixed: `packed % base_units_per_input_unit == 0` (`not_whole_packs`) and `packed ≤ base_quantity` (`over_ordered`); All zero → `NothingPackedException`. Then take locks in one fixed order: the order (already held), the store via `next_bill_number` (`FOR NO KEY UPDATE`), then every product on the order ascending. Only then, measured with `extra = packed − ordered > 0`: `extra ≤ available` using `committed_by_product` including this order (`over_available`). Create `Bill(status="awaiting_payment", number=<from next_bill_number>, creator_user_id=tenant.user_id, version=1, total_paise=Σ)` and `BillLine`s for packed > 0 at the order line's frozen price (`price_for_base_quantity`), flush, `deduct_stock_for_bill`; store `packed_base_quantity`/`confirmed_by`, `order.bill_id`. Route `POST /{order_id}/pack` with `orders.pack`.
- [ ] **Step 4: Run** `PT tests/test_orders_pack.py tests/test_billing_steps.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "feat(orders): pack an order into a bill with one stock deduction"`

---

### Task 6: Hand over, pay, return

**Files:**
- Modify: `src/orders/service.py`, `src/orders/router.py`, `src/orders/schemas.py`
- Test: `tests/test_orders_handover.py`

**Interfaces:**
- Consumes: Task 1 `validate_settlement(db, store_id=…, request=…, total_paise=bill.total_paise, customer=order.customer)`, `record_settlement`; existing `CashCheckoutRequest`, `UpiCheckoutRequest`.
- Produces: `PayOrderRequest` = discriminated union on `method`: `{"method":"cash","amount_tendered_paise": NonNegativeInt}` | `{"method":"upi","upi_reference": str (trimmed, non-empty)}`; `OrderService.hand_over(...)`, `OrderService.pay(..., request)`, `OrderService.return_order(..., remark)`.

- [ ] **Step 1: Write the failing tests.**

```python
async def test_hand_over_follows_fulfilment() -> None: ...  # pickup → ready_for_pickup, delivery → out_for_delivery
async def test_cash_payment_completes_order_and_bill_with_change() -> None:
    # bill 22800, tendered 25000
    assert body["status"] == "completed"
    assert bill["status"] == "completed" and bill["settlement"]["change_due_paise"] == 2200
    assert bill["settlement"]["customer_id"] == body["customer"]["id"]
async def test_cash_below_total_is_refused() -> None: ...  # 400 cash_received_too_low; order unchanged
async def test_upi_payment_needs_a_configured_profile() -> None: ...  # 400 upi_not_configured, then 200 after PUT payment profile
async def test_pay_before_hand_over_is_rejected() -> None: ...  # 409 order_invalid_transition from packed
async def test_return_puts_stock_back_and_cancels_the_bill() -> None:
    assert body["status"] == "returned" and body["status_reason"] == "Customer ne mana kiya"
    assert stock_after == 100000 and bill["status"] == "cancelled"
    assert return_entries == [("return", 1520)]
    assert manifest_after["stock_revision"] == manifest_before["stock_revision"] + 1
async def test_completed_order_cannot_be_returned() -> None: ...  # 409
```

- [ ] **Step 2: Run** `PT tests/test_orders_handover.py -q` — expect 404/405.
- [ ] **Step 3: Implement.** Pay: load bill (`selectinload` lines + settlement), map to the checkout request type (`upi_confirmation="manual"`, `customer=None`), `validate_settlement`, `record_settlement(customer=order.customer)`. Return: lock products ascending, add back per product from bill lines, `InventoryLedgerEntry(type="return", delta=+qty, bill_id=bill.id, reason=f"Returned order #{order.number}")`, `product.version += 1`, bill `cancelled`, `version += 1`, mark stock. Routes `POST /{order_id}/hand-over|pay|return` with `orders.manage`.
- [ ] **Step 4: Run** `PT tests/test_orders_handover.py tests/test_orders_pack.py -q` — pass.
- [ ] **Step 5: Commit** `git commit -m "feat(orders): hand over, cash or UPI payment, and returns"`

---

### Task 7: Committed stock in sync, and concurrency with the counter

**Files:**
- Modify: `src/sync/schemas.py` (`StockSnapshotItem.committed_base_quantity: int`), `src/sync/service.py:_load_stock_items`, `tests/test_sync_api.py:61` (`STOCK_ITEM_KEYS` gains `committed_base_quantity`)
- Test: `tests/test_orders_sync.py`, `tests/test_orders_concurrency.py`

**Interfaces:**
- Consumes: `committed_by_product` (Task 3), accept/pack (Tasks 4–5).
- Produces: stock snapshot items with `committed_base_quantity` (0 when none).

- [ ] **Step 1: Write the failing tests.**

```python
# tests/test_orders_sync.py
async def test_stock_snapshot_shows_committed_for_accepted_orders_only() -> None:
    assert item(pid)["committed_base_quantity"] == 0      # placed
    ...  # accept
    assert item(pid)["committed_base_quantity"] == 1500
    ...  # pack
    assert item(pid)["committed_base_quantity"] == 0 and item(pid)["stock_base_quantity"] == 98500

# tests/test_orders_concurrency.py  (style of tests/test_checkout_concurrency.py: two clients, asyncio.gather)
async def test_counter_checkout_and_order_accept_on_two_products_both_finish() -> None: ...  # products A,B; bill has B then A, order has A then B; both 200 within timeout
async def test_counter_checkout_and_pack_never_oversell() -> None:
    # stock 1000 g; counter bill 800 g and order pack 800 g at once
    assert sorted(codes) == [200, 409] and final_stock == 200
```

- [ ] **Step 2: Run** `PT tests/test_orders_sync.py tests/test_orders_concurrency.py tests/test_sync_api.py -q` — expect key/field failures.
- [ ] **Step 3: Implement** `_load_stock_items` reading `committed_by_product(session, store_id=store_id)` inside the same snapshot read and filling the new field.
- [ ] **Step 4: Run** the full backend suite: `PT -q -k "not real_model"` — all pass.
- [ ] **Step 5: Commit** `git commit -m "feat(orders): committed stock in the stock snapshot"`; then `graphify update .` from the repo root.
