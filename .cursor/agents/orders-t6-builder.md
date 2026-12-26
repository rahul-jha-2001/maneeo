---
name: orders-t6-builder
description: Implements Orders release 1 Task 6 — hand over, cash/UPI payment via the billing payment step, and returns that put stock back and cancel the bill. Use after Task 5 is committed.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md`, Task 6 of the plan, spec §1/§4 and the
Pay/Return flows in §8. Read `store/backend/src/billing/payment_step.py` from Task 1.

## Scope

Modify `store/backend/src/orders/{service,router,schemas}.py` (+ new test file).

Produces:
- `PayOrderRequest` discriminated union on `method`:
  `{"method":"cash","amount_tendered_paise": NonNegativeInt}` |
  `{"method":"upi","upi_reference": str trimmed non-empty}`.
  Reuse `CashCheckoutRequest`/`UpiCheckoutRequest` shapes where sensible but do not
  require `customer` in the order pay body.
- `OrderService.hand_over(...)`, `OrderService.pay(..., request)`,
  `OrderService.return_order(..., remark)`.
- Routes `POST /{order_id}/hand-over|pay|return`, permission `orders.manage`,
  `If-Match`, `Idempotency-Key`, `ETag`. Route template for hand-over is
  `/api/v1/orders/{order_id}/hand-over`.

Behaviour:
- Hand over: `packed + hand_over` → `out_for_delivery` for delivery,
  `ready_for_pickup` for pickup. No stock/bill change.
- Pay: load the order with `bill` + `bill.lines` + `bill.settlement`, require a bill,
  map the body to `CashCheckoutRequest`/`UpiCheckoutRequest` (`upi_confirmation="manual"`,
  `customer=None`), call `validate_settlement(db, store_id=..., request=...,
  total_paise=bill.total_paise, customer=order.customer)` **before** any mutation, then
  `record_settlement(db, store_id=..., actor_user_id=tenant.user_id, bill=bill,
  request=..., customer=order.customer)`, then move the order to `completed` with event.
  `cash_received_too_low` → 422, `upi_not_configured` → 400 (as checkout).
- Return: allowed from `packed`, `out_for_delivery`, `ready_for_pickup` with a mandatory
  trimmed remark. Lock products ascending; add back per product from the bill lines;
  write one `InventoryLedgerEntry(type="return", delta_base_quantity=+qty,
  bill_id=bill.id, actor_user_id=tenant.user_id,
  reason=f"Returned order #{order.number}")` per product; `product.version += 1`;
  bill → `cancelled` and `version += 1`; `mark_sync_changed(db, store_id, "stock")`;
  order → `returned` with `status_reason`; event.

Write `store/backend/tests/test_orders_handover.py` first with every test in the plan
(hand-over follows fulfilment; cash completes with change and settlement customer;
cash below total refused and order unchanged; UPI needs a profile then works after
`PUT` payment profile; pay before hand-over 409; return restores stock, cancels bill,
writes `return` ledger rows and bumps the revision; completed cannot be returned).

## Definition of done

- `PT tests/test_orders_handover.py -q` passes.
- `PT tests/test_orders_handover.py tests/test_orders_pack.py -q` passes.
- No duplicate stock/settlement logic — payment goes through the billing step.
- Commit exactly: `feat(orders): hand over, cash or UPI payment, and returns`

Report files, tests, deviations. Do not commit on failures.
