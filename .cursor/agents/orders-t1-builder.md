---
name: orders-t1-builder
description: Implements Orders release 1 Task 1 — splits billing checkout into deduct_stock_for_bill, validate_settlement/record_settlement, and next_bill_number without changing checkout behaviour. Use when starting the orders backend plan.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md` in full, then Task 1 of
`docs/superpowers/plans/2026-11-03-orders-backend.md`, then §3 of
`docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md`.

## Scope

Refactor only — no new API surface, no behaviour change to checkout.

Create:
- `store/backend/src/billing/stock_step.py` with
  `async def deduct_stock_for_bill(db, *, store_id, actor_user_id, bill) -> None`.
  It sums `bill.lines` per product, locks products `FOR UPDATE` in ascending UUID
  order scoped to the store, raises `InsufficientStockException(details={"product_id": str(id),
  "available": int, "required": int})`, snapshots cost onto each line (same all-or-none
  rules as today), deducts, inserts one `InventoryLedgerEntry(type="sale",
  delta_base_quantity=-qty, reason=f"Sale on bill #{bill.number}", bill_id=bill.id,
  actor_user_id=actor_user_id)` per product, bumps `product.version`, and calls
  `mark_sync_changed(db, store_id, "stock")`. Missing product → `NotFoundException`.
  It must NOT commit, flush the sync changes, or touch the bill status.
- `store/backend/src/billing/payment_step.py` with
  `async def validate_settlement(db, *, store_id, request, total_paise, customer) -> None`
  (today's cash-below-total / UPI-profile / credit-customer-and-due-date checks, plus the
  unsupported-method guard) and
  `async def record_settlement(db, *, store_id, actor_user_id, bill, request, customer)
  -> BillSettlement` (per-method settlement values, settlement row, bill total/status
  `completed`/completed_at/version+1/updated_at; wire `settlement.customer` and
  `bill.settlement` in memory).
- `store/backend/src/billing/numbers.py` with
  `async def next_bill_number(db, store_id) -> int` (store row `FOR UPDATE`, then
  `max(Bill.number)+1`).

Modify:
- `store/backend/src/billing/checkout_service.py` to call the steps and keep today's order:
  idempotency → bill lock/guards → UPI profile check → customer upsert →
  `validate_settlement` → `deduct_stock_for_bill` → `record_settlement` →
  response → idempotency complete → `flush_sync_changes` → commit.
  `CheckoutService.checkout` keeps its signature and response exactly.
- `store/backend/src/billing/draft_commands.py` so `DraftCommandService.create` uses
  `next_bill_number` instead of its inline store-lock+max query.

Write `store/backend/tests/test_billing_steps.py` first with the three tests in the plan
(deduct + one sale entry + cost snapshot; short stock refuses with the exact
`details` and changes nothing; `next_bill_number` continues the store sequence).
Build the bill through the API as the plan shows.

## Definition of done

- `PT tests/test_billing_steps.py -q` passes.
- `PT tests/test_billing_steps.py tests/test_checkout.py tests/test_checkout_concurrency.py tests/test_billing.py tests/test_billing_workspace.py -q` passes.
- No change to `tests/test_checkout.py`, any `tests/test_billing*.py`, or the public
  checkout response shape.
- `git diff` contains only the files above.
- Commit exactly: `refactor(billing): split checkout into stock and payment steps`

Report back: files changed, tests run with results, and any deviation from the plan
with the reason. Do not commit if a named test fails.
