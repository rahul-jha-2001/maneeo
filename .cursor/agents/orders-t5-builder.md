---
name: orders-t5-builder
description: Implements Orders release 1 Task 5 — pack an accepted order into an awaiting_payment bill with exactly-once stock deduction, pack-line validation and frozen prices. Use after Task 4 is committed.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md`, Task 5 of the plan, spec §1/§4 and the
Pack flow in §8. Read `store/backend/src/billing/stock_step.py` and
`store/backend/src/billing/numbers.py` from Task 1 before writing code.

## Scope

Modify `store/backend/src/orders/{service,router,schemas}.py` (+ new test file).

Produces:
- `PackLine(order_line_id: UUID, packed_base_quantity: NonNegativeInt,
  confirmed_by: Literal["scan","photo","manual"] | None)`
- `PackRequest(lines: list[PackLine])`
- `OrderService.pack(db, tenant, order_id, expected_version, idempotency_key, request)
  -> OrderResponse` with `bill_id` and `bill_total_paise` in the response.
- `POST /{order_id}/pack`, permission `orders.pack`, `If-Match`,
  `Idempotency-Key`, `ETag`.

Behaviour, after the shared transition guard:
1. Validate the line ids form exactly the order's line-id set — missing, repeated or
   foreign ids → `422 invalid_pack_lines`, nothing changes.
2. Per line: packed > 0 requires `confirmed_by`. Fixed options:
   `packed % base_units_per_input_unit == 0` (`not_whole_packs`) and
   `packed <= ordered base_quantity` (`over_ordered`) → `422 invalid_packed_quantity`
   with `{"order_line_id": str, "reason": ...}`. Measured with
   `extra = packed − ordered > 0`: lock products ascending and require
   `extra <= available` (committed **including** this order) → reason `over_available`.
3. All zero → `409 nothing_packed`, no bill created.
4. Create `Bill(status="awaiting_payment", number=await next_bill_number(...),
   creator_user_id=tenant.user_id, version=1, total_paise=Σ)`, one `BillLine` per
   packed>0 line at the **order line's frozen** `unit_price_paise`/
   `priced_base_quantity` via `price_for_base_quantity` on the packed quantity.
   Flush, then `deduct_stock_for_bill(db, store_id=..., actor_user_id=tenant.user_id,
   bill=bill)` (the stock step marks the stock revision). Persist
   `packed_base_quantity`/`confirmed_by`, set `order.bill_id`.
5. Return the packed order response; `bill_total_paise` equals the created bill total.

Write `store/backend/tests/test_orders_pack.py` first with every test listed in the plan,
including the exactly-once retry, price-freeze, zero-line omission, nothing packed,
fixed/loose quantity rules, real-stock shortage, exact line-set validation, and the
deactivated-product-after-placing case.

## Definition of done

- `PT tests/test_orders_pack.py -q` passes.
- `PT tests/test_orders_pack.py tests/test_billing_steps.py -q` passes.
- Two packs with different Idempotency-Keys produce **one** `sale` ledger row and a 409
  on the second; verify directly in the test.
- Commit exactly: `feat(orders): pack an order into a bill with one stock deduction`

Report files, tests, deviations. Do not commit on failures.
