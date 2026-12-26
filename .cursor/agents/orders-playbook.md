# Orders release 1 — shared playbook

Reference document for the `orders-t*-builder` and `orders-t*-reviewer` subagents.
Read this in full before starting any task.

## Sources of truth (read in this order)

1. `docs/superpowers/plans/2026-11-03-orders-backend.md` — task list, file map, exact interfaces.
2. `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` — tables (§2), state machine (§1), API (§4), flows (§8).
3. `docs/superpowers/specs/2026-11-03-whatsapp-orders-prd.md` — intent only; do not invent scope.

## Non-negotiable constraints

- All work is under `backend/`. No Flutter/app changes in release 1.
- Test prefix (`PT`):
  `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest`
- Postgres is already running on `localhost:5434`. Never drop/migrate any database other than `retail_db_test` (`tests/db_guard.py` enforces this).
- Order statuses, exactly: `placed, accepted, declined, cancelled, packed, out_for_delivery, ready_for_pickup, completed, returned`.
- Fulfilment: `pickup, delivery`. Payment method: `cod`. `confirmed_by`: `scan, photo, manual`.
- Bill statuses: `draft, awaiting_payment, completed, cancelled`.
- Permissions: `orders.read`, `orders.manage`, `orders.pack`. `cashier` gets all three; owner gets all through `ALL_PERMISSIONS` in `src/stores/dependencies.py`.
- Committed = Σ `order_lines.base_quantity` over `accepted` orders. Available = `stock_base_quantity − committed`. Never stored.
- Counter checkout API/behaviour and existing tests (`tests/test_checkout.py`, `tests/test_checkout_concurrency.py`, `tests/test_billing*.py`) must not change.
- Product rows are always locked `FOR UPDATE` in ascending UUID order.
- Idempotency route templates: `/api/v1/orders/{order_id}/<action>` with action in `accept, decline, cancel, pack, hand-over, pay, return`.
- Remarks are trimmed, 1–500 chars. Money is integer paise; prices via `src.shared.money.price_for_base_quantity`.
- Every write endpoint: `Idempotency-Key` (via `src.shared.dependencies.require_idempotency_key`), `If-Match` on existing resources (`require_if_match`), `ETag: "<version>"` response header.
- Errors are `AppException` subclasses in `src/shared/errors.py` with the codes named in the plan. Never raise bare `HTTPException`.

## Codebase map (already verified)

- `store/backend/src/billing/checkout_service.py` — `CheckoutService.checkout` currently does: idempotency claim, bill `FOR UPDATE` + eager loads, status/version/creator/device/empty guards, UPI profile check, customer upsert, method validations, ascending product locks, stock check, cost snapshot, deduct + `InventoryLedgerEntry(type="sale", delta=-qty, bill_id=...)`, `mark_sync_changed(..., "stock")`, settlement row, bill completed, idempotency complete, `flush_sync_changes`, commit.
- `store/backend/src/billing/draft_commands.py` — `DraftCommandService.create` takes `SELECT stores … FOR UPDATE` then `max(Bill.number)+1` for per-store bill numbers (lines ~146-154 in the plan's numbering).
- `store/backend/src/billing/models.py` — `Bill` (chk_bills_status currently `draft|completed|cancelled`), `BillLine`, `BillSettlement`.
- `store/backend/src/billing/service.py` — `_to_bill_response`, `BillingService.list_bills(status=...)`; when `status` is falsy it must exclude `awaiting_payment`.
- `store/backend/src/catalog/models.py` — `Product` (`stock_base_quantity`, `version`, `cost_price_paise`, `cost_basis_base_quantity`, `is_active`), `SellingOption` (`kind`, `price_paise`, `priced_base_quantity`, `base_units_per_input_unit`, `is_active`, `product_id`).
- `store/backend/src/customers/service.py` — `CustomerService.upsert_for_checkout(db, store_id=, phone_number=, display_name=)` normalises the phone and flushes.
- `store/backend/src/inventory/models.py` — `InventoryLedgerEntry` (`type`, `delta_base_quantity`, `bill_id`, `actor_user_id`, `reason`). Note the DB check `chk_inventory_ledger_sale_shape`: `type='sale'` requires negative delta + non-null `bill_id`.
- `store/backend/src/sync/revisions.py` — `mark_sync_changed(db, store_id, "stock")` is transaction-local; `flush_sync_changes(db)` must run before commit.
- `store/backend/src/sync/service.py` — `_load_stock_items` selects product id/stock/version/updated_at; `store/backend/src/sync/schemas.py` — `StockSnapshotItem`.
- `store/backend/src/shared/idempotency.py` — `ScopedIdempotency.claim(db, scope_type="store_user", scope_id=f"{store_id}:{user_id}", http_method=, route_template=, idempotency_key=, request_hash=, user_id=, store_id=)` → `claim.is_owner` / `claim.response_body`; `ScopedIdempotency.complete(db, claim=, response_code=, response_body=)`.
- `store/backend/src/shared/request_hash.py` — `canonical_request_hash(path_params=, body=, preconditions=)`.
- `store/backend/src/stores/dependencies.py` — `TenantContext` (`store_id`, `user_id`, `permissions`, `user`, `store`), `require_permission(code)`, `ALL_PERMISSIONS`, `ROLE_PERMISSIONS`.
- `store/backend/src/main.py` — routers registered at the bottom; add `orders_router` there.
- `store/backend/alembic/env.py` — new model modules must be imported for autogenerate/`check`.
- Current alembic head: `c3d4e5f60718`. New migration `down_revision = "c3d4e5f60718"`.
- Tests: `tests/conftest.py` (`bootstrap_test_store`), `tests/draft_sync_helpers.py` (`create_product`, `bootstrap_store`), `tests/test_sync_api.py:register_cashier` (generalise it in `tests/orders_helpers.py`), `tests/test_checkout_concurrency.py` (two-client `asyncio.gather` style), `tests/migration_helpers.py` (`migration_db` fixture).

## Workflow every builder must follow

1. Read the task section of the plan and the spec sections it cites.
2. Write the failing tests **first**, exactly as enumerated in the plan (plus any obvious invariant the plan implies).
3. Run them and confirm they fail for the expected reason (missing module/route/schema — not a typo).
4. Implement the smallest coherent change that satisfies the interfaces.
5. Run the task's own tests, then every regression test named in the task, then `PT -q -k "not real_model"` if the task touches shared code.
6. Fix root causes, not test expectations. Never weaken or delete an existing assertion.
7. Only then commit with the exact message from the plan.

Style rules: follow surrounding code (type hints, `Mapped[...]`, dataclasses, `@staticmethod` services, FastAPI dependency style). Keep imports sorted like neighbours. Do not add new dependencies.

## Workflow every reviewer must follow

1. `git diff --stat` and `git diff` since the task's base commit; read every changed file.
2. Re-read the task section + spec section; check interface names, statuses, error codes and HTTP codes match **exactly**.
3. Run the task's tests yourself. Re-run the named regression tests. Paste the `PT` summary line you got into your report and compare it with the builder's commit body.
4. Adversarially probe the task's own "Review Focus" item from the plan, and the cross-store / idempotency / version / permission angles.
5. Look for: hidden N+1s, missing `store_id` filters, locks taken in a non-ascending order, commits inside a helper that should not commit, stock going negative, ledger rows with the wrong shape, response fields missing from the declared schema.
6. Report `VERDICT: APPROVE` or `VERDICT: REQUEST CHANGES` with numbered Critical / Warning / Nit findings, each with file:line and the exact fix. Reviewers do not edit code.

## Commit discipline

One commit per task, message exactly as written in the plan. The commit body ends with the exact last line of the task's `PT` run (e.g. `802 passed, 2 skipped in 160.2s`); a commit without it is not done. Never commit unrelated dirty files (the repo has unrelated untracked `reports/` and `research_notes/` — leave them alone). Never `git add -A`.
